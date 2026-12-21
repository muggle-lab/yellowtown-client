begin;
select set_config('test.a', gen_random_uuid()::text,true),set_config('test.b', gen_random_uuid()::text,true);
insert into auth.users(id) values(current_setting('test.a')::uuid),(current_setting('test.b')::uuid);
insert into public.school_favorites(user_id,kindergarten_code)
select current_setting(k)::uuid,gen_random_uuid() from unnest(array['test.a','test.b']) as k;
insert into public.user_neighborhoods(user_id,district,dong_name)
select current_setting(k)::uuid,(select district from public.community_districts limit 1),'테스트동' from unnest(array['test.a','test.b']) as k;
set local role authenticated;
do $$
declare k text;
begin
 foreach k in array array['test.a','test.b'] loop
  perform set_config('request.jwt.claim.sub',current_setting(k),true);
  if (select count(*) from public.school_favorites) <> 1 or exists(select from public.school_favorites where user_id<>auth.uid()) then raise exception 'favorites isolation'; end if;
  if (select count(*) from public.user_neighborhoods) <> 1 or exists(select from public.user_neighborhoods where user_id<>auth.uid()) then raise exception 'location isolation'; end if;
  if private.can_read_reviews() then raise exception 'review eligibility'; end if;
 end loop;
end $$;
select 'passed' as isolation;
rollback;
