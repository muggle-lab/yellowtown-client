create table public.user_blocks (
  blocker_id uuid not null default auth.uid() references auth.users on delete cascade,
  blocked_id uuid not null references auth.users on delete cascade,
  nickname text not null check (length(nickname) between 1 and 100),
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index user_blocks_target on public.user_blocks(blocked_id);
alter table public.user_blocks enable row level security;
revoke all on public.user_blocks from public, anon, authenticated;
grant select, insert(blocked_id,nickname), delete on public.user_blocks to authenticated;
create policy list_own_blocks on public.user_blocks for select to authenticated using (blocker_id = (select auth.uid()));
create policy add_own_block on public.user_blocks for insert to authenticated with check (blocker_id = (select auth.uid()));
create policy remove_own_block on public.user_blocks for delete to authenticated using (blocker_id = (select auth.uid()));
create view public.visible_reviews with (security_invoker = true) as
select r.id, r.kindergarten_code, r.body, r.author_id, r.created_at, r.nickname, r.rating
from public.reviews r
where not exists (select 1 from public.user_blocks b
                  where b.blocker_id = (select auth.uid()) and b.blocked_id = r.author_id);
revoke all on public.visible_reviews from public, anon, authenticated;
grant select on public.visible_reviews to authenticated;
