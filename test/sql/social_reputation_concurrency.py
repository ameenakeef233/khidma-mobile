"""Local-only concurrent retry checks against the restored reputation schema."""
import concurrent.futures
import json
import subprocess

PSQL = ['/opt/homebrew/opt/postgresql@17/bin/psql', '-h', '/private/tmp/khidma-job-handoff/socket', '-p', '55442', '-d', 'khidma_social_qa6', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1']
def query(sql):
    result = subprocess.run(PSQL + ['-c', sql], text=True, capture_output=True, timeout=30)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip()

assert query("select current_database() like 'khidma_social_qa%' and current_setting('listen_addresses')=''") == 't'
DRIVER='ce000000-0000-0000-0000-000000000001'
RIDER='ce000000-0000-0000-0000-000000000002'
TRIP='cf000000-0000-0000-0000-000000000001'
query(f"""insert into auth.users(id,email) values('{DRIVER}','social-race-driver@example.invalid'),('{RIDER}','social-race-rider@example.invalid');
insert into profiles(id,name,email,role,is_active) select id,'Social concurrency QA',email,2,true from auth.users where id in ('{DRIVER}','{RIDER}');
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status)
values('{TRIP}','{RIDER}','{DRIVER}','Campus',2,102,'Town',2.1,102.1,3,5,now(),'completed','unpaid');""")
def as_rider(sql):
    return query(f"begin;set role authenticated;set qa.uid='{RIDER}';{sql};commit;")
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    ids=list(pool.map(lambda _:as_rider(f"select social_submit_review('transport','{TRIP}',5,'On time')"),range(4)))
    assert len(set(ids))==1,ids
    list(pool.map(lambda _:as_rider(f"select social_follow('{DRIVER}',true)"),range(4)))
counts=json.loads(query(f"""select jsonb_build_object(
 'reviews',(select count(*) from community_reviews where source_id='{TRIP}'),
 'follows',(select count(*) from community_follows where follower_id='{RIDER}' and followed_id='{DRIVER}'),
 'review_notifications',(select count(*) from notifications where type='community_review' and user_id='{DRIVER}'),
 'follow_notifications',(select count(*) from notifications where type='community_follow' and user_id='{DRIVER}'))"""))
assert counts==dict(reviews=1,follows=1,review_notifications=1,follow_notifications=1),counts
query(f"delete from transport_bookings where id='{TRIP}';delete from profiles where id in ('{DRIVER}','{RIDER}');delete from auth.users where id in ('{DRIVER}','{RIDER}');")
print('PASS: four concurrent review retries return one review; four follows create one edge and one notification each.')
