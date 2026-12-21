-- Development only. Synthetic rows and queued events are rolled back.
begin;
do $$
declare
 a uuid := gen_random_uuid(); b uuid := gen_random_uuid();
 district_a text; town_a text; town_b text; post uuid; school uuid;
 op text; remaining integer;
begin
 select district,community_id into strict district_a,town_a from public.community_districts limit 1;
 select community_id into strict town_b from public.community_districts where community_id<>town_a limit 1;
 select code into strict school from public.kindergartens limit 1;
 insert into auth.users(id) values(a),(b);
 insert into public.user_neighborhoods(user_id,district,dong_name) values(a,district_a,'테스트동');
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',a::text,true);
 insert into public.reviews(kindergarten_code,body,rating) values(school,'테스트 후기입니다. 테스트 종료 후 롤백합니다.',5);
 insert into public.community_posts(community_id,topic,title,body,nickname)
 values(town_a,'일반','권한 검사','테스트 본문','테스트') returning id into post;
 insert into public.community_comments(post_id,body,nickname) values(post,'댓글','테스트');
 insert into storage.objects(bucket_id,name) values('community-photos',a||'/test.jpg'),('avatars',a||'/test.jpg');
 if not exists(select from storage.objects where name=a||'/test.jpg' and bucket_id='community-photos') then raise exception 'own photo missing'; end if;
 begin
  insert into public.community_posts(community_id,topic,title,body,nickname) values(town_b,'일반','권한 검사','테스트 본문','테스트');
  raise exception 'wrong district';
 exception when insufficient_privilege then null; end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 insert into public.reviews(kindergarten_code,body,rating) values(school,'두 번째 계정의 테스트 후기입니다. 테스트 종료 후 롤백합니다.',5);
 if not exists(select from public.reviews where author_id=a) then raise exception 'review positive control'; end if;
 foreach op in array array['reviews','community_posts','community_comments'] loop
  begin
   execute format('update public.%I set body=$1 where author_id=$2',op) using '변경',a;
   get diagnostics remaining=row_count;
   if remaining<>0 then raise exception 'unexpected update %',op; end if;
  exception when insufficient_privilege then null; end;
  execute format('delete from public.%I where author_id=$1',op) using a;
  execute format('select count(*) from public.%I where author_id=$1',op) into remaining using a;
  if remaining<>1 then raise exception 'unexpected delete %',op; end if;
 end loop;
 begin
  insert into public.community_comments(post_id,body,nickname) values(post,'댓글','테스트');
  raise exception 'unverified comment';
 exception when insufficient_privilege then null; end;
 if exists(select from storage.objects where name=a||'/test.jpg') then raise exception 'foreign photo'; end if;
 foreach op in array array['community-photos','avatars'] loop
  begin
   insert into storage.objects(bucket_id,name) values(op,a||'/other.jpg');
   raise exception 'foreign upload %',op;
  exception when insufficient_privilege then null; end;
 end loop;
end $$;
select 'passed' as authorization;
rollback;
