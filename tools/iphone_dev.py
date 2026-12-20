#!/usr/bin/env python3
"""Keep wireless Flutter debug alive and hot reload saved Dart files.

Start: ./run_iphone.sh start --device <iPhone ID> (remembered locally).
Inspect or stop: ./run_iphone.sh status / ./run_iphone.sh stop.
Private runtime configuration and Flutter logs stay in ignored .dart_tool/.
"""
import argparse
import errno
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import shutil
import signal
import subprocess
import sys
import time

PROJECT = Path(__file__).resolve().parents[1]


def snapshot(project):
    result = {}
    for path in (project / "lib").rglob("*.dart"):
        try:
            stat = path.stat()
            result[str(path)] = (stat.st_mtime_ns, stat.st_size)
        except OSError:
            pass  # Editors can replace a file during a save.
    return result


def write_json(path, value):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(value))
    temporary.replace(path)


def read_json(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def is_running(root):
    with (root / "session.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return False
        except BlockingIOError:
            return True


def run_session(project, root, config, state, stopping):
    """Use a PTY for Flutter's official interactive hot reload command."""
    previous = snapshot(project)
    pending = busy = ready = ever_ready = False
    changed_at = 0.0
    disconnected_at = None
    tail = ""
    log_path = root / "flutter-private.log"
    if log_path.exists():
        log_path.replace(root / "flutter-previous-private.log")
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(project)
        os.execv(config["flutter"], [
            config["flutter"], "run", "--verbose", "--ipv6", "--no-pub",
            "--device-timeout", "15", "-d", config["device"],
            "--dart-define-from-file=dart_defines.json",
        ])
    state.update(phase="starting", flutter_pid=pid, ready=False,
                 reload_in_progress=False, launch_count=state["launch_count"] + 1)

    def publish():
        state["updated_at"] = time.time()
        write_json(root / "status.json", state)

    publish()
    try:
        with log_path.open("wb", buffering=0) as log:
            while not stopping() and not (root / "stop.request").exists():
                current = snapshot(project)
                now = time.monotonic()
                if disconnected_at is not None and now - disconnected_at > 30:
                    break
                if current != previous:
                    pending, changed_at, previous = True, now, current
                if ready and pending and not busy and now - changed_at >= 0.6:
                    try:
                        os.write(fd, b"r")
                    except OSError as error:
                        if error.errno != errno.EIO:
                            raise
                        break
                    pending, busy, tail = False, True, ""
                    state["reload_in_progress"] = True
                    log.write(b"\n[SAVE_RELOAD] Saved Dart file; requesting hot reload.\n")
                    publish()
                if not select.select([fd], [], [], 0.3)[0]:
                    continue
                try:
                    data = os.read(fd, 65536)
                except OSError as error:
                    if error.errno != errno.EIO:
                        raise
                    break
                if not data:
                    break
                log.write(data)
                tail = (tail + data.decode("utf-8", errors="replace"))[-16000:]
                if not ready and disconnected_at is None and "Flutter run key commands." in tail:
                    ready = ever_ready = True
                    state.update(phase="connected", ready=True)
                    tail = ""
                    publish()
                if busy and any(text in tail for text in (
                    "Reloaded ", "Hot reload was rejected", "Hot reload failed",
                    "Try again after fixing",
                )):
                    if "Reloaded " in tail:
                        state["save_reload_count"] += 1
                    busy, tail = False, ""
                    state["reload_in_progress"] = False
                    publish()
                if "Lost connection to device" in tail:
                    ready, busy, tail = False, False, ""
                    disconnected_at = now
                    state.update(phase="disconnected", ready=False, reload_in_progress=False)
                    publish()
                    # Keep draining the PTY so verbose shutdown cannot block on
                    # a full output buffer and prevent Flutter from exiting.
    finally:
        # Signal Flutter itself; its shutdown handles the platform debugger.
        try:
            os.kill(pid, signal.SIGINT)
        except ProcessLookupError:
            pass
        deadline = time.monotonic() + 8
        while True:
            exited, _ = os.waitpid(pid, os.WNOHANG)
            if exited:
                break
            if time.monotonic() >= deadline:
                try:
                    os.kill(pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                os.waitpid(pid, 0)
                break
            if select.select([fd], [], [], 0.1)[0]:
                try:
                    os.read(fd, 65536)
                except OSError:
                    time.sleep(0.1)
        os.close(fd)
        state.update(ready=False, reload_in_progress=False, flutter_pid=None)
        publish()
    return ever_ready


def supervise(project, root, config):
    with (root / "session.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 0
        (root / "stop.request").unlink(missing_ok=True)
        stopped = False

        def stop(_signum, _frame):
            nonlocal stopped
            stopped = True

        signal.signal(signal.SIGINT, stop)
        signal.signal(signal.SIGTERM, stop)
        state = dict(supervisor_pid=os.getpid(), phase="starting", ready=False,
                     wireless=True, launch_count=0, save_reload_count=0,
                     reload_in_progress=False, flutter_pid=None)
        failures = 0
        try:
            while not stopped and not (root / "stop.request").exists():
                connected = run_session(project, root, config, state, lambda: stopped)
                failures = 0 if connected else min(failures + 1, 4)
                delay = min(8 * (2 ** failures), 60)
                state.update(phase="waiting_to_reconnect", retry_at=time.time() + delay)
                write_json(root / "status.json", state)
                deadline = time.monotonic() + delay
                while time.monotonic() < deadline:
                    if stopped or (root / "stop.request").exists():
                        break
                    time.sleep(0.3)
        finally:
            state.update(phase="stopped", ready=False, flutter_pid=None,
                         reload_in_progress=False)
            write_json(root / "status.json", state)
            (root / "stop.request").unlink(missing_ok=True)
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs="?", default="start",
                        choices=["start", "status", "stop", "foreground"])
    parser.add_argument("--device", help="Paired iPhone ID; remembered locally")
    parser.add_argument("--flutter", help="Flutter executable; remembered locally")
    parser.add_argument("--project", type=Path, default=PROJECT)
    args = parser.parse_args()
    project = args.project.resolve()
    root = project / ".dart_tool" / "iphone_dev"
    os.umask(0o077)
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    running = is_running(root)
    if args.command == "status":
        state = read_json(root / "status.json")
        state["supervisor_active"] = running
        print(json.dumps(state))
        return 0
    if args.command == "stop":
        if running:
            (root / "stop.request").touch()
            print("Stopping wireless debug and automatic reconnect.")
        else:
            print("Wireless debug supervisor is already stopped.")
        return 0
    if running:
        print("Wireless debug supervisor is already active.")
        return 0
    config = read_json(root / "settings.json")
    config.update({key: value for key, value in
                   (("device", args.device), ("flutter", args.flutter)) if value})
    config["flutter"] = config.get("flutter") or shutil.which("flutter")
    if not config.get("flutter") or not config.get("device"):
        parser.error("First start needs --device <iPhone ID> and Flutter on PATH or --flutter.")
    config["flutter"] = str(Path(config["flutter"]).resolve())
    if not Path(config["flutter"]).is_file() or not os.access(config["flutter"], os.X_OK):
        parser.error("Flutter executable was not found.")
    if not (project / "dart_defines.json").is_file():
        parser.error("Restore the local dart_defines.json before starting.")
    write_json(root / "settings.json", config)
    if args.command == "foreground":
        return supervise(project, root, config)
    # Survive the launching terminal or chat ending.
    with (root / "supervisor-private.log").open("ab") as log:
        subprocess.Popen([sys.executable, str(Path(__file__).resolve()),
                          "foreground", "--project", str(project)],
                         stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                         start_new_session=True, close_fds=True)
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and not is_running(root):
        time.sleep(0.1)
    if not is_running(root):
        print("Could not start wireless debug; check the private supervisor log.", file=sys.stderr)
        return 1
    print("Wireless debug supervisor started. Save Dart files to hot reload.")
    print("It will relaunch after disconnects. Use ./run_iphone.sh stop to stop it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
