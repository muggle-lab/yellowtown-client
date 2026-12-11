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
