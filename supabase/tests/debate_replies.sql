-- Temporary fixtures. pg_net dispatch is transactional and never committed.
begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); i uuid:=gen_random_uuid();
 g uuid; root uuid; child uuid; nested uuid; d date:=(now() at time zone 'UTC')::date;
begin
 insert into auth.users(id) values(a),(b);
 insert into public.parenting_topics values(d,'test','test'),(d-1,'test','test') on conflict do nothing;
 perform set_config('request.jwt.claim.sub',a::text,true);
 g:=(public.community_push_settings_v2(i,gen_random_uuid()::text,false,true,false,false)->>'generation')::uuid;
 insert into public.parenting_comments(day,nickname,body) values(d-1,'A','root') returning id into root;
 begin
  insert into public.parenting_comments(day,nickname,body,reply_to_comment_id) values(d,'A','wrong day',root);
  raise exception 'accepted wrong day';
 exception when raise_exception then if sqlerrm <> 'reply target unavailable' then raise; end if; end;
 insert into public.parenting_comments(day,nickname,body,reply_to_comment_id) values(d-1,'A','self',root);
 assert not exists(select from private.debate_reply_jobs where generation=g);
 perform set_config('request.jwt.claim.sub',b::text,true);
 insert into public.parenting_comments(day,nickname,body,reply_to_comment_id) values(d-1,'B','child',root) returning id into child;
 assert (select count(*)=1 from public.claim_debate_reply_push() where generation=g and comment_id=child and day=d-1);
 perform set_config('request.jwt.claim.sub',a::text,true);
 insert into public.parenting_comments(day,nickname,body,reply_to_comment_id) values(d-1,'A','nested',child) returning id into nested;
 assert (select parent_id=root and reply_to_comment_id=child from public.debate_threads where id=nested);
 assert not exists(select from private.debate_reply_jobs where comment_id=nested);
 perform public.community_push_settings_v2(i,null,true,false,false,false);
 perform set_config('request.jwt.claim.sub',b::text,true);
 insert into public.parenting_comments(day,nickname,body,reply_to_comment_id) values(d-1,'B','muted',root);
 assert (select count(*)=1 from private.debate_reply_jobs where generation=g);
 delete from public.parenting_comments where id=child;
 assert (select reply_to_comment_id is null from public.parenting_comments where id=nested);
 delete from public.parenting_comments where id=root;
 assert not exists(select from public.parenting_comments where id=nested);
end $$;
select 'passed' as result;
rollback;
