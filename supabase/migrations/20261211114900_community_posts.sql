-- 동네이야기: 내 동네 인증, 글·댓글·공감, 사진, 준비 중 지역 알림.
-- 설계는 supabase/community-regions.md "위치 인증으로 커뮤니티 진입".
--
-- 읽기는 누구나 한다(로그인 전 둘러보기 포함). 쓰기는 그 커뮤니티의 동네를 인증한 사용자만 한다.
-- 인증은 Edge Function community-location이 좌표를 역지오코딩해 verify_neighborhood()로만 저장한다.
-- 좌표는 저장하지 않는다. 동네는 2곳까지이고 만료는 없다.
-- 커뮤니티는 user_neighborhoods.district → community_districts로 찾으므로 매핑을 고치면 바로 따라간다.

-- 내 동네 ----------------------------------------------------------------
create table public.user_neighborhoods (
  user_id uuid not null references auth.users on delete cascade,
  -- 시군구 코드가 바뀌면 행정구역 변경 마이그레이션에서 함께 옮긴다(on update cascade).
  district text not null references public.community_districts(district) on update cascade,
  dong_name text not null check (char_length(dong_name) between 1 and 40),
  verified_at timestamptz not null default now(),
  primary key (user_id, district)
);
alter table public.user_neighborhoods enable row level security;
revoke all on public.user_neighborhoods from public, anon, authenticated;
grant select, delete on public.user_neighborhoods to authenticated;
create policy read_own_neighborhoods on public.user_neighborhoods
  for select to authenticated using (user_id = (select auth.uid()));
create policy remove_own_neighborhood on public.user_neighborhoods
  for delete to authenticated using (user_id = (select auth.uid()));

create view public.my_neighborhoods with (security_invoker = true) as
select n.district, n.dong_name, n.verified_at, d.label as district_label, d.community_id
from public.user_neighborhoods n
join public.community_districts d using (district)
where n.user_id = (select auth.uid());
revoke all on public.my_neighborhoods from public, anon, authenticated;
grant select on public.my_neighborhoods to authenticated;

-- 이 커뮤니티에서 인증한 동 이름. 인증하지 않았으면 null.
create function private.verified_dong(p_user uuid, p_community text)
returns text language sql stable security definer set search_path = '' as $$
  select n.dong_name from public.user_neighborhoods n
  join public.community_districts d on d.district = n.district
  where n.user_id = p_user and d.community_id = p_community
  order by n.verified_at desc limit 1
$$;
revoke all on function private.verified_dong(uuid, text) from public;

-- Edge Function(service_role)만 부른다. 같은 커뮤니티의 동네가 있으면 바꾸고,
-- p_replace가 있으면 그 동네를 바꾸고, 아니면 2곳 미만일 때만 추가한다.
create function public.verify_neighborhood(p_user uuid, p_district text, p_dong text, p_replace text default null)
returns public.user_neighborhoods language plpgsql security definer set search_path = '' as $$
declare
  v_community text;
  v_row public.user_neighborhoods;
begin
  perform pg_advisory_xact_lock(hashtextextended(p_user::text, 0));
  select community_id into v_community from public.community_districts where district = p_district;
  if v_community is null then
    raise exception 'unmapped district %', p_district using errcode = 'P0002';
  end if;
  if exists (select 1 from public.user_neighborhoods n
             join public.community_districts d on d.district = n.district
             where n.user_id = p_user and d.community_id = v_community) then
    delete from public.user_neighborhoods n using public.community_districts d
    where d.district = n.district and n.user_id = p_user and d.community_id = v_community;
  elsif p_replace is not null then
    delete from public.user_neighborhoods where user_id = p_user and district = p_replace;
    if not found then
      raise exception 'neighborhood to replace not found' using errcode = 'P0002';
    end if;
  elsif (select count(*) from public.user_neighborhoods where user_id = p_user) >= 2 then
    raise exception 'neighborhood limit reached' using errcode = 'P0001', hint = 'limit';
  end if;
  insert into public.user_neighborhoods (user_id, district, dong_name)
  values (p_user, p_district, p_dong)
  returning * into v_row;
  return v_row;
end $$;
revoke all on function public.verify_neighborhood(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.verify_neighborhood(uuid, text, text, text) to service_role;

-- 매핑에 없는 시군구에서 인증을 시도한 기록. 좌표는 남기지 않는다.
create table public.community_lookup_failures (
  id bigint generated always as identity primary key,
  district text not null,
  area_name text not null,
  created_at timestamptz not null default now()
);
alter table public.community_lookup_failures enable row level security;
revoke all on public.community_lookup_failures from public, anon, authenticated;
grant insert on public.community_lookup_failures to service_role;

-- 준비 중 지역이 열리면 알려 달라는 신청.
create table public.community_area_alerts (
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  district text not null check (district ~ '^\d{5}$'),
  area_name text not null check (char_length(area_name) between 1 and 60),
  created_at timestamptz not null default now(),
  primary key (user_id, district)
);
alter table public.community_area_alerts enable row level security;
revoke all on public.community_area_alerts from public, anon, authenticated;
grant select, insert (district, area_name), delete on public.community_area_alerts to authenticated;
create policy read_own_alerts on public.community_area_alerts
  for select to authenticated using (user_id = (select auth.uid()));
create policy add_own_alert on public.community_area_alerts
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy remove_own_alert on public.community_area_alerts
  for delete to authenticated using (user_id = (select auth.uid()));

-- 글 ----------------------------------------------------------------------
create table public.community_posts (
  id uuid primary key default gen_random_uuid(),
  community_id text not null references public.communities(id),
  district_label text,  -- 구 필터. null은 시 전체
  topic text not null check (topic in ('유치원', '놀이·체험', '병원', '나눔', '일반')),
  title text not null check (char_length(btrim(title)) between 1 and 60),
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  photo_paths text[] not null default '{}' check (cardinality(photo_paths) <= 10),
  author_id uuid not null default auth.uid() references auth.users on delete cascade,
  nickname text not null check (char_length(nickname) between 1 and 100),
  dong_name text not null,  -- 작성 시점의 인증 동. 트리거가 채운다
  like_count integer not null default 0,
  comment_count integer not null default 0,
  created_at timestamptz not null default now()
);
create index community_posts_feed on public.community_posts (community_id, created_at desc);
create index community_posts_author on public.community_posts (author_id);

create function private.prepare_community_post() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.author_id := auth.uid();
  new.dong_name := private.verified_dong(new.author_id, new.community_id);
  if new.dong_name is null then
    raise exception '이 커뮤니티에서 동네 인증이 필요합니다' using errcode = '42501';
  end if;
  if new.district_label is not null and not exists (
    select 1 from public.community_districts
    where community_id = new.community_id and label = new.district_label) then
    raise exception 'unknown district label %', new.district_label using errcode = '23514';
  end if;
  if exists (select 1 from unnest(new.photo_paths) p
             where p not like new.author_id::text || '/%') then
    raise exception '본인이 올린 사진만 첨부할 수 있습니다' using errcode = '42501';
  end if;
  new.like_count := 0;
  new.comment_count := 0;
  new.created_at := now();
  return new;
end $$;
create trigger prepare_community_post before insert on public.community_posts
  for each row execute function private.prepare_community_post();

alter table public.community_posts enable row level security;
revoke all on public.community_posts from public, anon, authenticated;
grant select on public.community_posts to anon, authenticated;
grant insert (community_id, district_label, topic, title, body, photo_paths, nickname),
  delete on public.community_posts to authenticated;
create policy read_posts on public.community_posts for select to anon, authenticated using (true);
create policy write_own_post on public.community_posts
  for insert to authenticated with check (author_id = (select auth.uid()));
create policy delete_own_post on public.community_posts
  for delete to authenticated using (author_id = (select auth.uid()));

-- 댓글 --------------------------------------------------------------------
create table public.community_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts on delete cascade,
  parent_id uuid references public.community_comments on delete cascade,  -- 답글은 한 단계만
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  author_id uuid not null default auth.uid() references auth.users on delete cascade,
  nickname text not null check (char_length(nickname) between 1 and 100),
  dong_name text not null,
  created_at timestamptz not null default now()
);
create index community_comments_post on public.community_comments (post_id, created_at);

create function private.prepare_community_comment() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_community text;
  v_parent public.community_comments;
begin
  select community_id into v_community from public.community_posts where id = new.post_id;
  new.author_id := auth.uid();
  new.dong_name := private.verified_dong(new.author_id, v_community);
  if new.dong_name is null then
    raise exception '이 커뮤니티에서 동네 인증이 필요합니다' using errcode = '42501';
  end if;
  if new.parent_id is not null then
    select * into v_parent from public.community_comments where id = new.parent_id;
    if v_parent.post_id is distinct from new.post_id then
      raise exception 'parent comment belongs to another post' using errcode = '23514';
    end if;
    new.parent_id := coalesce(v_parent.parent_id, v_parent.id);
  end if;
  new.created_at := now();
  return new;
end $$;
create trigger prepare_community_comment before insert on public.community_comments
  for each row execute function private.prepare_community_comment();

alter table public.community_comments enable row level security;
revoke all on public.community_comments from public, anon, authenticated;
grant select on public.community_comments to anon, authenticated;
grant insert (post_id, parent_id, body, nickname), delete on public.community_comments to authenticated;
create policy read_comments on public.community_comments for select to anon, authenticated using (true);
create policy write_own_comment on public.community_comments
  for insert to authenticated with check (author_id = (select auth.uid()));
create policy delete_own_comment on public.community_comments
  for delete to authenticated using (author_id = (select auth.uid()));

-- 공감 --------------------------------------------------------------------
create table public.community_post_likes (
  post_id uuid not null references public.community_posts on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index community_post_likes_user on public.community_post_likes (user_id);

create function private.check_community_like() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.user_id := auth.uid();
  if private.verified_dong(new.user_id,
       (select community_id from public.community_posts where id = new.post_id)) is null then
    raise exception '이 커뮤니티에서 동네 인증이 필요합니다' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger check_community_like before insert on public.community_post_likes
  for each row execute function private.check_community_like();

alter table public.community_post_likes enable row level security;
revoke all on public.community_post_likes from public, anon, authenticated;
grant select, insert (post_id), delete on public.community_post_likes to authenticated;
create policy read_own_likes on public.community_post_likes
  for select to authenticated using (user_id = (select auth.uid()));
create policy add_own_like on public.community_post_likes
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy remove_own_like on public.community_post_likes
  for delete to authenticated using (user_id = (select auth.uid()));

-- 글의 공감·댓글 수. 공감 행은 본인 것만 보이므로 수는 글에 따로 쌓는다.
create function private.count_community_reactions() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_delta integer := case tg_op when 'INSERT' then 1 else -1 end;
  v_post uuid := case tg_op when 'INSERT' then new.post_id else old.post_id end;
begin
  if tg_table_name = 'community_post_likes' then
    update public.community_posts set like_count = greatest(like_count + v_delta, 0) where id = v_post;
  else
    update public.community_posts set comment_count = greatest(comment_count + v_delta, 0) where id = v_post;
  end if;
  return null;
end $$;
create trigger count_community_likes after insert or delete on public.community_post_likes
  for each row execute function private.count_community_reactions();
create trigger count_community_comments after insert or delete on public.community_comments
  for each row execute function private.count_community_reactions();

-- 앱이 읽는 목록. 차단한 사용자의 글·댓글은 빼고, 내 공감 여부를 붙인다.
create view public.community_feed with (security_invoker = true) as
select p.id, p.community_id, p.district_label, p.topic, p.title, p.body, p.photo_paths,
       p.author_id, p.nickname, p.dong_name, p.like_count, p.comment_count, p.created_at,
       exists (select 1 from public.community_post_likes l
               where l.post_id = p.id and l.user_id = (select auth.uid())) as liked
from public.community_posts p
where not exists (select 1 from public.user_blocks b
                  where b.blocker_id = (select auth.uid()) and b.blocked_id = p.author_id);
revoke all on public.community_feed from public, anon, authenticated;
grant select on public.community_feed to anon, authenticated;

create view public.community_comment_list with (security_invoker = true) as
select c.id, c.post_id, c.parent_id, c.body, c.author_id, c.nickname, c.dong_name, c.created_at
from public.community_comments c
where not exists (select 1 from public.user_blocks b
                  where b.blocker_id = (select auth.uid()) and b.blocked_id = c.author_id);
revoke all on public.community_comment_list from public, anon, authenticated;
grant select on public.community_comment_list to anon, authenticated;

-- 사진 --------------------------------------------------------------------
-- community-photos/<auth.uid()>/<uuid>.<ext>. 공개 URL로 읽는다.
-- 회원탈퇴 시 delete-account 함수가 폴더를 지운다.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('community-photos', 'community-photos', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "community-photos: 본인 폴더에 업로드"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'community-photos'
              and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "community-photos: 본인 파일 삭제"
  on storage.objects for delete to authenticated
  using (bucket_id = 'community-photos'
         and (storage.foldername(name))[1] = (select auth.uid())::text);
