create table public.kindergarten_recruitments (
  kindergarten_code uuid not null references public.kindergartens(code),
  school_year integer not null,
  starts_on date not null,
  ends_on date not null check (ends_on >= starts_on),
  notice_url text check (notice_url like 'https://%'),
  primary key (kindergarten_code, school_year)
);
alter table public.kindergarten_recruitments enable row level security;
revoke all on public.kindergarten_recruitments from public, anon, authenticated;
grant select on public.kindergarten_recruitments to anon, authenticated;
create policy read_recruitments on public.kindergarten_recruitments
  for select to anon, authenticated using (true);
