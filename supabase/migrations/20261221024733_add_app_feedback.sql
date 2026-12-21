-- One insert keeps the optional screenshot and feedback atomic.
create table public.app_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category text not null check (category in ('불편한 점','기능 제안','정보 수정','기타')),
  body text not null check (char_length(body) between 1 and 1000 and body ~ '[^[:space:]]'),
  photo bytea check (octet_length(photo) between 1 and 2097152),
  created_at timestamptz not null default now()
);
create index app_feedback_user_id_idx on public.app_feedback(user_id);
alter table public.app_feedback enable row level security;
revoke all on public.app_feedback from public, anon, authenticated;
grant insert (user_id,category,body,photo) on public.app_feedback to authenticated;
grant select on public.app_feedback to service_role;
create policy submit_own_feedback on public.app_feedback
  for insert to authenticated with check (user_id = (select auth.uid()));
