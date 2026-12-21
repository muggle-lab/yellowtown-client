begin;
do $$
declare u uuid := (select id from auth.users limit 1);
begin
 if u is null then u := gen_random_uuid(); insert into auth.users(id) values(u); end if;
 if has_function_privilege('anon','public.reserve_external_request(text,uuid)','execute')
 or has_function_privilege('authenticated','public.reserve_external_request(text,uuid)','execute') then raise exception 'unexpected grants'; end if;
 delete from private.community_write_limits where actor=u and action='location_verify';
 delete from private.external_request_limits;
 for i in 1..5 loop
  if not public.reserve_external_request('verify',u) then raise exception 'early limit'; end if;
 end loop;
 if public.reserve_external_request('verify',u) then raise exception 'missing limit'; end if;
end $$;
set local role service_role;
select public.reserve_external_request('search');
do $$
begin
 for i in 1..120 loop perform public.reserve_external_request('lookup'); end loop;
 begin
  perform public.reserve_external_request('lookup');
  raise exception 'missing global limit';
 exception when sqlstate 'PT429' then null;
 end;
end $$;
select 'passed' as result;
rollback;
