begin;
-- Auth changes the active email only after its configured confirmation flow.
-- Keep the profile copy synchronized with that authoritative change.
create function public.sync_confirmed_profile_email() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.email is not null and btrim(new.email)<>'' then
  update public.profiles set email=new.email where id=new.id and email is distinct from new.email;
 end if;
 return new;
end $$;
revoke all on function public.sync_confirmed_profile_email() from public,anon,authenticated;
create trigger sync_confirmed_profile_email after update of email on auth.users
 for each row when(old.email is distinct from new.email) execute function public.sync_confirmed_profile_email();
commit;
