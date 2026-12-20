"""Exercise reconnect and save handling with a fake interactive Flutter process."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

RUNNER = Path(__file__).resolve().parents[2] / "tools" / "iphone_dev.py"
FAKE_FLUTTER = r'''
import os, select, signal, sys, time, tty
from pathlib import Path
tty.setraw(sys.stdin.fileno())
print("Flutter run key commands.", flush=True)
while True:
    if Path("disconnect.request").exists():
        Path("disconnect.request").unlink()
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        print("Lost connection to device.", flush=True)
        # Flutter's verbose shutdown can exceed the PTY buffer. The supervisor
        # must keep reading after disconnect, rather than leave this blocked.
        for _ in range(2000):
            print("Finishing debugger shutdown " + "x" * 80, flush=True)
        break
    if select.select([sys.stdin], [], [], .05)[0]:
        if os.read(sys.stdin.fileno(), 1) == b"r":
            print("Performing hot reload...", flush=True)
            time.sleep(.3)
            print("Reloaded 1 of 10 libraries.", flush=True)
'''


class WirelessDebugTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.project = Path(self.temporary.name)
        (self.project / "lib").mkdir()
        self.dart = self.project / "lib" / "main.dart"
        self.dart.write_text("void main() {}\n")
        (self.project / "dart_defines.json").write_text("{}")
        self.flutter = self.project / "fake_flutter"
        self.flutter.write_text("#!" + sys.executable + "\n" + FAKE_FLUTTER)
        self.flutter.chmod(0o700)
        self.root = self.project / ".dart_tool" / "iphone_dev"

    def cli(self, *args):
        return subprocess.run([sys.executable, str(RUNNER), *args,
                               "--project", str(self.project)],
                              capture_output=True, text=True, timeout=10)

    def state(self):
        try:
            return json.loads((self.root / "status.json").read_text())
        except FileNotFoundError:
            return {}

    def wait_for(self, predicate, timeout=15):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            state = self.state()
            if predicate(state):
                return state
            time.sleep(.1)
        self.fail("Timed out; state: " + str(self.state()))

    def tearDown(self):
        self.cli("stop")
        deadline = time.monotonic() + 12
        while time.monotonic() < deadline:
            if not json.loads(self.cli("status").stdout)["supervisor_active"]:
                break
            time.sleep(.1)
        else:
            self.fail("Supervisor did not stop")
        self.temporary.cleanup()

    def test_saved_changes_and_reconnect_keep_one_supervisor(self):
        result = self.cli("start", "--device", "fake-phone",
                          "--flutter", str(self.flutter))
        self.assertEqual(result.returncode, 0, result.stderr)
        initial = self.wait_for(lambda state: state.get("ready"))
        duplicate = self.cli("start")
        self.assertIn("already active", duplicate.stdout)
        self.assertEqual(self.state()["supervisor_pid"], initial["supervisor_pid"])
        # Several editor writes form one Save; repeat to catch stale log matching.
        for expected in (1, 2):
            for _ in range(3):
                os.utime(self.dart, None)
                time.sleep(.08)
            self.wait_for(lambda state: state.get("save_reload_count") == expected
                          and not state.get("reload_in_progress"))
        (self.project / "disconnect.request").touch()
        self.wait_for(lambda state: state.get("phase") == "waiting_to_reconnect")
        reconnected = self.wait_for(lambda state: state.get("ready")
                                   and state.get("launch_count") == 2)
        self.assertEqual(reconnected["supervisor_pid"], initial["supervisor_pid"])
        self.assertEqual(reconnected["save_reload_count"], 2)
        os.utime(self.dart, None)
        self.wait_for(lambda state: state.get("save_reload_count") == 3
                      and not state.get("reload_in_progress"))
        self.assertEqual((self.root / "settings.json").stat().st_mode & 0o077, 0)
        self.cli("stop")
        self.wait_for(lambda state: state.get("phase") == "stopped")

    def test_missing_local_config_does_not_start(self):
        (self.project / "dart_defines.json").unlink()
        result = self.cli("start", "--device", "fake-phone",
                          "--flutter", str(self.flutter))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("dart_defines.json", result.stderr)
        self.assertFalse(json.loads(self.cli("status").stdout)["supervisor_active"])


if __name__ == "__main__":
    unittest.main()
