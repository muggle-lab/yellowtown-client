-- Run only in a fresh disposable PostgreSQL database via psql.
\set ON_ERROR_STOP on
begin;
create role anon;
create role authenticated;
create role service_role;
create schema auth;
create schema private;
create function auth.uid() returns uuid language sql as 'select current_setting(''test.uid'')::uuid';
create table auth.users(id uuid primary key);
create table public.user_blocks(blocker_id uuid,blocked_id uuid);
create table public.community_posts(id uuid primary key,author_id uuid);
create table public.community_comments(id uuid primary key, post_id uuid, author_id uuid,parent_id uuid);
\ir ../migrations/20261214131034_community_push.sql
alter table community_comments add column nickname text default '이웃', add column body text default '댓글', add column created_at timestamptz default now();

\ir ../migrations/20261217145802_community_inbox.sql
do $$
declare
 a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
 p uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); t uuid:=gen_random_uuid();
 u uuid; job record;
begin
 foreach u in array array[a,b,c] loop
   insert into auth.users values(u);
   perform set_config('test.uid',u::text,true);
   perform public.community_push_settings(u,u::text,true,true);
 end loop;
 insert into community_posts values(p,a);
 insert into community_comments values(r,p,b,null,null);
 insert into community_comments values(t,p,c,r,r);
 insert into community_comments values(gen_random_uuid(),p,a,r,t);
 insert into community_comments values(gen_random_uuid(),p,a,null,null),(gen_random_uuid(),p,b,r,r),(gen_random_uuid(),p,c,r,null);
 assert (select count(*)=3 from private.push_jobs);
 perform set_config('test.uid',a::text,true);
 assert public.community_inbox(a)='1'::jsonb;
 assert public.community_inbox(a,true)->0->>'id'=r::text;
 assert public.community_inbox(a,false,array[t])='1'::jsonb;
 assert public.community_inbox(a,false,array[r])='0'::jsonb;
 perform set_config('test.uid',b::text,true);
 assert public.community_inbox(b,true)->0->>'id'=t::text;
 assert public.community_inbox(b)='1'::jsonb;
 begin
   perform public.community_inbox(a);
   raise exception 'wrong account accepted';
 exception when insufficient_privilege then null; end;
 perform set_config('test.uid',c::text,true);
 assert public.community_inbox(c)='1'::jsonb;
 assert not has_function_privilege('anon','public.community_inbox(uuid,boolean,uuid[])','execute');
 begin
   insert into community_comments values(gen_random_uuid(),p,b,t,r);
   raise exception 'bad target accepted';
 exception when check_violation then null; end;
 for job in select * from claim_community_push() loop
   assert job.token::uuid=case job.comment_id when r then a when t then b else c end;
   assert job.kind=case when job.comment_id=r then 'post_comment' else 'comment_reply' end;
   perform finish_community_push(job.event_id,1,job.token,'retry');
 end loop;
 assert (select count(*)=3 from private.push_jobs where attempt=1);
 assert not exists(select from claim_community_push());
 update private.push_jobs set due=now();
 insert into user_blocks values(b,a);
 delete from community_comments where id=t;
 assert not exists(select from claim_community_push());
 delete from user_blocks;
 insert into community_comments values(gen_random_uuid(),p,c,null,null);
 select * into strict job from claim_community_push();
 assert not exists(select from claim_community_push());
 perform finish_community_push(job.event_id,1,job.token,'invalid');
 assert not exists(select from private.push_devices where owner=a);
 -- Two devices, token rotation, preference changes, logout, account switch.
 perform set_config('test.uid',b::text,true);
 perform public.community_push_settings(p,p::text,true,true);
 insert into community_comments values(gen_random_uuid(),p,c,r,r);
 assert (select count(*)=2 from private.push_jobs where status='pending');
 perform public.community_push_settings(b,gen_random_uuid()::text,true,false);
 assert not exists(select from claim_community_push());
 perform public.community_push_settings(b,null,true,true,true);
 assert (select count(*)=1 from private.push_devices where owner=b);
 perform set_config('test.uid',c::text,true);
 perform public.community_push_settings(p,p::text,true,true);
 assert not exists(select from private.push_devices where owner=b);
 insert into community_comments values(gen_random_uuid(),p,a,r,r);
 assert not exists(select from claim_community_push());
 assert not has_function_privilege('authenticated','public.claim_community_push()','execute');
end $$;
set local role authenticated;
select public.community_inbox(current_setting('test.uid')::uuid);
rollback;
