-- Included by the isolated fixture only; never run against hosted data.
reset role;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000002')) as next_invite \gset
select (:'next_invite'::jsonb->>'id') as next_invitation_id \gset
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000002')) as duplicate_invite \gset
select qa_assert(:'next_invite'::jsonb=:'duplicate_invite'::jsonb,'pending in-app invitation is idempotent');
select campus_action('revoke_invite',jsonb_build_object('id',:'next_invitation_id'));
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
select qa_reject('select campus_action(''accept_invite'',jsonb_build_object(''id'','''||:'next_invitation_id'||'''))','revoked invite rejected');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000002')) as exp_invite \gset
select (:'exp_invite'::jsonb->>'id') as exp_invitation_id \gset
update campus_invites set expires_at=now() where id=:'exp_invitation_id';
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
select qa_reject('select campus_action(''accept_invite'',jsonb_build_object(''id'','''||:'exp_invitation_id'||'''))','exact expiration rejected');
select qa_assert(campus_invitation(:'exp_invitation_id')->>'status'='expired','expired invitation presentation');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('connect','{"user_id":"00000000-0000-0000-0000-000000000004"}');
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select campus_action('accept_connection','{"user_id":"00000000-0000-0000-0000-000000000001"}');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000004')) as directed \gset
select (:'directed'::jsonb->>'id') as direct_invitation_id \gset
select set_config('qa.uid','00000000-0000-0000-0000-000000000005',false);
select qa_assert(campus_invitation(:'direct_invitation_id') is null,'wrong recipient cannot inspect invitation');
select qa_reject('select campus_action(''accept_invite'',jsonb_build_object(''id'','''||:'direct_invitation_id'||'''))','wrong recipient cannot accept invitation');
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select campus_action('decline_invite',jsonb_build_object('id',:'direct_invitation_id'));
select qa_reject('select campus_action(''accept_invite'',jsonb_build_object(''id'','''||:'direct_invitation_id'||'''))','declined invitation cannot be accepted');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000004')) as directed2 \gset
select (:'directed2'::jsonb->>'id') as direct_invitation_id2 \gset
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select campus_action('accept_invite',jsonb_build_object('id',:'direct_invitation_id2'));
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('set_role',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000004','role','admin'));
select campus_action('transfer',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000004'));
select qa_reject('select campus_action(''delete_circle'',jsonb_build_object(''circle_id'','''||:'circle'||'''))','previous owner cannot delete Circle after transfer');
select campus_action('leave',jsonb_build_object('circle_id',:'circle'));
select qa_reject('select campus_thread('''||:'circle'||''')','former owner loses message history access');
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select qa_assert((select owner_id=auth.uid() from campus_circles where id=:'circle'),'ownership transfer retains a valid member owner');
select campus_action('message',jsonb_build_object('circle_id',:'circle','body','Readable message','client_id',gen_random_uuid()));
select qa_assert(jsonb_array_length(campus_thread(:'circle'))=2,'Circle thread returns authorized messages');
select qa_assert(not exists(select from jsonb_array_elements(campus_thread(:'circle')) m where m ? 'email'),'message previews exclude profile email');
select campus_action('read',jsonb_build_object('circle_id',:'circle','until',now()));
select qa_assert((select unread=0 from campus_inbox() where circle_id=:'circle'),'read cursor clears unread count');

-- Explicit points, current source eligibility, viewport limits and privacy.
insert into carpool_rides values('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','Campus','Library',now()+interval '1 hour','open',1,4);
insert into marketplace_listings values('20000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','QA Book',12.5,'available');
select qa_assert((select count(*)=0 from campus_radar(2,102,3,103)),'no automatic private coordinate publication');
select campus_action('publish_point','{"kind":"carpool","resource_id":"10000000-0000-0000-0000-000000000001","title":"Library gate","lat":2.5,"lng":102.86}');
select campus_action('publish_point','{"kind":"listing","resource_id":"20000000-0000-0000-0000-000000000001","title":"Book at campus gate","lat":2.5,"lng":102.86}');
select qa_assert((select count(*)=2 from campus_radar(2,102,3,103)),'explicit eligible points visible');
select qa_assert((select count(*)=0 from campus_radar(3,102,4,103)),'viewport excludes other areas');
update carpool_rides set seats_remaining=0;
select qa_assert((select count(*)=1 from campus_radar(2,102,3,103)),'full ride leaves Radar');
select qa_assert(campus_preview('carpool','10000000-0000-0000-0000-000000000001')->>'status'='unavailable','shared ride preview reflects full status');
update carpool_rides set seats_remaining=1,departure_at=now()+interval '5 minutes';
select qa_assert((select count(*)=1 from campus_radar(2,102,3,103)),'join cutoff excludes Radar ride');
update carpool_rides set departure_at=now()+interval '1 hour',status='completed';
update marketplace_listings set status='sold';
select qa_assert((select count(*)=0 from campus_radar(2,102,3,103)),'terminal content leaves Radar');
select set_config('qa.uid','00000000-0000-0000-0000-000000000005',false);
select qa_reject('select campus_action(''publish_point'',''{"kind":"listing","resource_id":"20000000-0000-0000-0000-000000000001","title":"No","lat":2.5,"lng":102.86}'')','non-owner cannot publish another listing');
select qa_reject('select campus_action(''publish_availability'',''{"lat":2.5011,"lng":102.8644}'')','ordinary user cannot advertise driver availability');
update profiles set role=2,is_active=true where id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('publish_availability','{"lat":2.5011,"lng":102.8644}');
select qa_assert((select count(*)=0 from campus_radar(2,102,3,103)),'single driver location never exposed');
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
select campus_action('publish_availability','{"lat":2.5012,"lng":102.8645}');
select set_config('qa.uid','00000000-0000-0000-0000-000000000003',false);
select campus_action('publish_availability','{"lat":2.5013,"lng":102.8646}');
select qa_assert((select count(*)=1 from campus_radar(2,102,3,103) where kind='availability' and lat=2.5 and lng=102.86 and resource_id is null),'availability exposes aggregate coarse cell only');
update campus_availability set expires_at=now();
select qa_assert((select count(*)=0 from campus_radar(2,102,3,103)),'stale availability excluded');

-- Account deletion must not silently destroy a Circle.
select qa_reject('delete from profiles where id=''00000000-0000-0000-0000-000000000004''','owner account deletion requires ownership resolution');
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
begin;
select campus_action('delete_circle',jsonb_build_object('circle_id',:'circle'));
rollback;
select qa_assert(campus_member(:'circle'),'transaction rollback preserves Circle and membership');
select campus_action('delete_circle',jsonb_build_object('circle_id',:'circle'));
select qa_assert(not exists(select from campus_messages where circle_id=:'circle'),'explicit Circle deletion removes its private messages');
select qa_assert((select count(*)=1 from carpool_rides),'Circle deletion leaves transport records untouched');

-- Realistic bounded discovery result (1,000 synthetic points).
insert into campus_public_points(owner_id,kind,resource_id,title,lat,lng)
select '00000000-0000-0000-0000-000000000004','location',gen_random_uuid(),'QA public meeting point '||i,2.5+(i%10)*0.0001,102.86+(i%10)*0.0001 from generate_series(1,1000)i;
select qa_assert((select count(*)=150 from campus_radar(2,102,3,103)),'Radar result capped at 150');
set role authenticated;
select qa_reject('insert into campus_public_points(owner_id,kind,resource_id,title,lat,lng) values(auth.uid(),''location'',gen_random_uuid(),''No'',0,0)','direct public point writes denied');
reset role;
