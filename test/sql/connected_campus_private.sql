reset role;
insert into transport_bookings values('30000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','accepted','unpaid',5.20);
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
set role authenticated;
select qa_reject('select campus_booking_summary(''solo'',''30000000-0000-0000-0000-000000000001'',''00000000-0000-0000-0000-000000000001'')','private summary helper cannot be called directly');
select campus_action('share_private','{"booking_kind":"solo","booking_id":"30000000-0000-0000-0000-000000000001","scope":"status","user_id":"00000000-0000-0000-0000-000000000004"}') as private_share \gset
select (:'private_share'::jsonb->>'id') as private_id \gset
select qa_assert(not(campus_preview('private',:'private_id') ? 'fee'),'status-only share omits financial fields');
select qa_reject('select campus_action(''share_private'',''{"booking_kind":"solo","booking_id":"30000000-0000-0000-0000-000000000001","scope":"receipt","user_id":"00000000-0000-0000-0000-000000000004"}'')','unpaid receipt creation rejected');
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select qa_assert(campus_preview('private',:'private_id')->>'status'='accepted','named recipient can inspect private status');
select qa_assert((select count(*)=0 from campus_private_shares),'recipient cannot enumerate share metadata or source booking IDs');
select qa_reject('select campus_action(''share_private'',''{"booking_kind":"solo","booking_id":"30000000-0000-0000-0000-000000000001","scope":"status","user_id":"00000000-0000-0000-0000-000000000001"}'')','private recipient cannot create another share of the source booking');
select set_config('qa.uid','00000000-0000-0000-0000-000000000005',false);
select qa_assert(campus_preview('private',:'private_id') is null,'unrelated account cannot open private share');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('message',jsonb_build_object('user_id','00000000-0000-0000-0000-000000000004','kind','private','resource_id',:'private_id','client_id',gen_random_uuid()));
select campus_action('revoke_private_share',jsonb_build_object('id',:'private_id'));
select set_config('qa.uid','00000000-0000-0000-0000-000000000004',false);
select qa_assert(campus_preview('private',:'private_id') is null,'private revocation is immediate');
reset role;
update transport_bookings set status='completed',payment_status='paid';
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('share_private','{"booking_kind":"solo","booking_id":"30000000-0000-0000-0000-000000000001","scope":"receipt","user_id":"00000000-0000-0000-0000-000000000004"}') as receipt_share \gset
select (:'receipt_share'::jsonb->>'id') as receipt_id \gset
select qa_assert(campus_preview('private',:'receipt_id')->>'fee'='5.20','receipt uses recorded amount');
select qa_assert(not(campus_preview('private',:'receipt_id') ?| array['pickup_name','destination_name','lat','lng','bill_code','reference','email']),'private receipt omits routes, location, gateway data and contacts');
update campus_private_shares set expires_at=now() where id=:'receipt_id';
select qa_assert(campus_preview('private',:'receipt_id') is null,'expired private receipt unavailable');
