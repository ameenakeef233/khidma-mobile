"""Six authenticated SQL clients, using only the disposable local QA cluster.

These are virtual PostgreSQL clients, not graphical devices or hosted sessions.
Run after connected_campus.sql has initialized the named disposable database.
"""
import concurrent.futures
import json
import subprocess
import sys
import threading
import uuid

database = sys.argv[1]
if not database.startswith("khidma_07b_disposable_campus"):
    raise SystemExit("Disposable campus database required")
command = ["/opt/homebrew/opt/postgresql@17/bin/psql", "-X", "-qAt", "-v", "ON_ERROR_STOP=1",
           "-h", "/private/tmp/khidma-campus-pg-socket", "-p", "55438", "-d", database]


def sql(statement, user=None, allowed_failure=False):
    prefix = (f"set qa.uid='{user}'; set role authenticated;" if user else "")
    result = subprocess.run(command, input=prefix + statement, text=True, capture_output=True)
    if result.returncode and not allowed_failure:
        raise AssertionError(result.stderr)
    return result


def action(name, data, user):
    payload = json.dumps(data).replace("'", "''")
    result = sql(f"select campus_action('{name}','{payload}'::jsonb);", user)
    return json.loads(result.stdout.strip())


assert sql("select current_setting('data_directory'),current_setting('listen_addresses');").stdout.strip() == "/private/tmp/khidma-campus-pg-data|"
users = [f"00000000-0000-0000-0000-{i:012}" for i in range(1, 7)]
# Existing synthetic blocks are removed in this isolated fixture, never hosted.
sql("delete from campus_blocks;")
circle = action("create_circle", {"name": "Six-client QA Circle"}, users[0])["id"]
invites = {}
for user in users[1:]:
    action("connect", {"user_id": user}, users[0])
    action("accept_connection", {"user_id": users[0]}, user)
    invites[user] = action("invite", {"circle_id": circle, "user_id": user}, users[0])["id"]

barrier = threading.Barrier(6)


def join_and_send(user):
    barrier.wait(timeout=20)
    if user != users[0]:
        action("accept_invite", {"id": invites[user]}, user)
        action("accept_invite", {"id": invites[user]}, user)
    client_id = str(uuid.uuid4())
    for _ in range(5):
        action("message", {"circle_id": circle, "body": "Synthetic concurrency message", "client_id": client_id}, user)
    return json.loads(sql(f"select campus_thread('{circle}');", user).stdout)


with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    histories = list(pool.map(join_and_send, users))
assert sql(f"select count(*) from campus_members where circle_id='{circle}';").stdout.strip() == "6"
assert sql(f"select count(*) from campus_messages where circle_id='{circle}';").stdout.strip() == "6"
print("PASS: six authenticated clients concurrently join and retry messages; six memberships, six messages")

plan = action("save_plan", {"circle_id": circle, "destination": "Campus library", "departure_at": "2027-12-07T08:00:00Z"}, users[0])["id"]


def respond(user):
    for response in ("interested", "joining", "interested"):
        action("respond", {"id": plan, "response": response}, user)


with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    list(pool.map(respond, users))
assert sql(f"select count(*) from campus_responses where plan_id='{plan}';").stdout.strip() == "6"
print("PASS: six concurrent response upserts preserve one response per participant")

race_circle = action("create_circle", {"name": "In-app invitation race"}, users[0])["id"]
invitation_id = action("invite", {"circle_id": race_circle,"user_id":users[1]}, users[0])["id"]
barrier = threading.Barrier(5)


def compete(user):
    barrier.wait(timeout=20)
    return sql(f"select campus_action('accept_invite','{{\"id\":\"{invitation_id}\"}}');", user, True).returncode == 0


with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
    winners = list(pool.map(compete, users[1:]))
assert sum(winners) == 1
assert sql(f"select count(*) from campus_members where circle_id='{race_circle}';").stdout.strip() == "2"
print("PASS: concurrent recipient-scoped invitation has exactly one winner and no duplicate memberships")

# Every client independently re-reads authoritative state after concurrent writes.
for user in users:
    rows = json.loads(sql(f"select campus_thread('{circle}');", user).stdout)
    assert len(rows) == 6
    action("read", {"circle_id": circle, "until": rows[0]["created_at"]}, user)
    assert sql(f"select unread from campus_inbox() where circle_id='{circle}';", user).stdout.strip() == "0"
print("PASS: all six clients converge on six messages and clear their own unread cursors")

action("remove_member", {"circle_id": circle, "user_id": users[5]}, users[0])
assert sql(f"select campus_thread('{circle}');", users[5], True).returncode != 0
assert sql(f"select campus_action('respond','{{\"id\":\"{plan}\",\"response\":\"joining\"}}');", users[5], True).returncode != 0
print("PASS: removed sixth client immediately loses thread and plan response access")
