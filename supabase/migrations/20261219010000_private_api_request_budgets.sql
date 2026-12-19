-- Private counters for billable APIs. No existing user or business data changes.
begin;
set local lock_timeout='5s';
set local statement_timeout='45s';
create table public.api_request_budgets (
 scope text not null,
 actor uuid not null,
 window_seconds integer not null check(window_seconds in(60,86400)),
 window_start timestamptz not null,
 requests integer not null check(requests>0),
 primary key(scope,actor,window_seconds,window_start)
);
alter table public.api_request_budgets enable row level security;
revoke all on public.api_request_budgets from public,anon,authenticated,service_role;
create index api_request_budgets_expiry on public.api_request_budgets(window_start);

create function public.consume_api_budget(p_actor uuid,p_scope text) returns jsonb
language plpgsql security definer set search_path=public,pg_temp as $$
declare
 limits integer[]; subject uuid; period integer; start_at timestamptz; current_count integer; cap integer;
 moment timestamptz; retry integer:=0; slot integer;
 global_actor constant uuid:='00000000-0000-0000-0000-000000000000';
begin
 if auth.role() is distinct from 'service_role' then raise exception 'Server authorization required.';end if;
 if p_actor is null or not exists(select from profiles where id=p_actor) then raise exception 'Existing account required.';end if;
 -- user minute/day, project minute/day. Caller cannot choose limits or reset rows.
 limits:=case p_scope
  when 'location_autocomplete' then array[90,500,300,2000]
  when 'location_details' then array[30,200,100,800]
  when 'location_reverse' then array[60,300,180,1000]
  when 'route' then array[60,400,180,1600]
  when 'smart_match' then array[6,120,24,480]
  else null end;
 if limits is null then raise exception 'Unsupported API scope.';end if;
 -- Serialize each scope so simultaneous workers cannot overspend either limit.
 perform pg_advisory_xact_lock(hashtextextended('khidma-api:'||p_scope,0));
 moment:=clock_timestamp();
 foreach subject in array array[p_actor,global_actor] loop
  foreach period in array array[60,86400] loop
   slot:=(case when subject=p_actor then 0 else 2 end)+(case when period=60 then 1 else 2 end);
   cap:=limits[slot];
   start_at:=to_timestamp(floor(extract(epoch from moment)/period)*period);
   select requests into current_count from api_request_budgets where scope=p_scope and actor=subject and window_seconds=period and window_start=start_at;
   if coalesce(current_count,0)>=cap then
    retry:=greatest(retry,ceil(extract(epoch from start_at+make_interval(secs=>period)-moment))::integer);
   end if;
  end loop;
 end loop;
 if retry>0 then return jsonb_build_object('allowed',false,'retry_after',retry);end if;
 foreach subject in array array[p_actor,global_actor] loop
  foreach period in array array[60,86400] loop
   start_at:=to_timestamp(floor(extract(epoch from moment)/period)*period);
   insert into api_request_budgets(scope,actor,window_seconds,window_start,requests) values(p_scope,subject,period,start_at,1)
    on conflict(scope,actor,window_seconds,window_start) do update set requests=api_request_budgets.requests+1;
  end loop;
 end loop;
 -- Bounded expiry cleanup keeps quota metadata short-lived without a new cron job.
 delete from api_request_budgets where ctid in(select ctid from api_request_budgets where window_start<moment-interval '2 days' order by window_start limit 500);
 return jsonb_build_object('allowed',true,'retry_after',0);
end $$;
revoke all on function public.consume_api_budget(uuid,text) from public,anon,authenticated;
grant execute on function public.consume_api_budget(uuid,text) to service_role;
notify pgrst,'reload schema';
commit;
