begin;
create table public.notices (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) between 1 and 120),
  body text not null check (length(trim(body)) between 1 and 10000),
  link text check (link ~ '^https://[^[:space:]/]+[^[:space:]]*$'),
  published boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.notices enable row level security;
revoke all on public.notices from public, anon, authenticated;
grant select on public.notices to anon, authenticated;
grant insert (title, body, link, published), update (title, body, link, published), delete on public.notices to authenticated;
create policy published_notices on public.notices for select to anon, authenticated using (published);
create policy notice_management on public.notices for all to authenticated
  using ((select auth.jwt()) -> 'app_metadata' ->> 'notice_admin' = 'true')
  with check ((select auth.jwt()) -> 'app_metadata' ->> 'notice_admin' = 'true');
insert into public.notices (title, body, link, published) values (
  '2027학년도 유치원 접수 일정',
  E'우선모집\n2026년 11월 2일 09:00 ~ 11월 4일 18:00\n\n일반모집\n2026년 11월 17일 09:00 ~ 11월 23일 18:00',
  'https://sse.icees.kr/boardCnts/fileDown.do?fileSeq=702c329c46ba4d4124f7318e9ab90467', true);
commit;

begin;
alter table public.notices
  add column button_label text check (length(trim(button_label)) between 1 and 60),
  add column source_name text check (length(trim(source_name)) between 1 and 120),
  add column source_url text check (source_url ~ '^https://[^[:space:]/]+[^[:space:]]*$'),
  add column starts_at timestamptz,
  add column ends_at timestamptz,
  add check (ends_at > starts_at),
  add check ((source_name is null) = (source_url is null)),
  add check (button_label is null or link is not null);
grant insert (button_label, source_name, source_url, starts_at, ends_at),
      update (button_label, source_name, source_url, starts_at, ends_at)
  on public.notices to authenticated;
alter policy published_notices on public.notices using (
  published and (starts_at is null or starts_at <= now()) and (ends_at is null or now() < ends_at)
);
-- Apply the public display rules even when an operator opens the mobile app.
create view public.home_notice with (security_invoker = true) as
  select title, body, link, button_label, source_name, source_url, ends_at
  from public.notices
  where published and (starts_at is null or starts_at <= now()) and (ends_at is null or now() < ends_at)
  order by created_at desc, id desc limit 1;
revoke all on public.home_notice from public, anon, authenticated;
grant select on public.home_notice to anon, authenticated;
commit;
