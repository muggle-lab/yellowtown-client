create table public.community_post_reports (
  post_id uuid not null references public.community_posts on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, reporter_id)
);
create index community_post_reports_reporter on public.community_post_reports(reporter_id);
alter table public.community_post_reports enable row level security;
revoke all on public.community_post_reports from public, anon, authenticated;
grant insert(post_id) on public.community_post_reports to authenticated;
create policy report_visible_post on public.community_post_reports
  for insert to authenticated with check (
    reporter_id = (select auth.uid()) and exists (
      select 1 from public.community_feed p
      where p.id = community_post_reports.post_id and p.author_id <> (select auth.uid())
    )
  );
