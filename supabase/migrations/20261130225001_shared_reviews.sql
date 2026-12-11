create schema if not exists private;
create table public.kindergartens(code uuid primary key);
insert into public.kindergartens(code) values ('1ecec08c-f4be-b044-e053-0a32095ab044'),
('1ecec08c-f4bf-b044-e053-0a32095ab044'),
('1ecec08c-f004-b044-e053-0a32095ab044'),
('1ecec08d-0a94-b044-e053-0a32095ab044'),
('1ecec08c-ee5f-b044-e053-0a32095ab044'),
('1ecec08d-0619-b044-e053-0a32095ab044'),
('1ecec08d-0a7d-b044-e053-0a32095ab044'),
('c9034bc5-3ded-452c-9ae8-5dfa8efe6ab4'),
('1ecec08d-01ee-b044-e053-0a32095ab044'),
('1ecec08c-f064-b044-e053-0a32095ab044'),
('1ecec08d-091e-b044-e053-0a32095ab044'),
('65baf910-a01a-44e5-b1cd-e14b56910137'),
('1ecec08c-f003-b044-e053-0a32095ab044'),
('1ecec08c-f436-b044-e053-0a32095ab044'),
('1ecec08c-f006-b044-e053-0a32095ab044');
create table public.reviews (
 id uuid primary key default gen_random_uuid(),
 kindergarten_code uuid not null references public.kindergartens(code),
 author_id uuid not null default auth.uid() references auth.users on delete cascade,
 body text not null check(length(trim(body)) between 1 and 4000),
 created_at timestamptz not null default now()
);
create index reviews_school_date on public.reviews(kindergarten_code,created_at desc);
create index reviews_author on public.reviews(author_id);
create table public.review_reports(
 review_id uuid references public.reviews on delete cascade,
 reporter_id uuid default auth.uid() references auth.users on delete cascade,
 reason text not null check(length(trim(reason)) between 1 and 4000),
 primary key(review_id,reporter_id)
);
create index reports_reporter on public.review_reports(reporter_id);
alter table public.reviews enable row level security;
alter table public.review_reports enable row level security;
alter table public.kindergartens enable row level security;
revoke all on public.reviews,public.kindergartens,public.review_reports from public,anon,authenticated;
grant select,insert(kindergarten_code,body),update(body),delete on public.reviews to authenticated;
grant insert(review_id,reason) on public.review_reports to authenticated;
create function private.can_read_reviews() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.reviews where author_id=auth.uid())
$$;
revoke all on function private.can_read_reviews() from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.can_read_reviews() to authenticated;
create function public.can_read_reviews() returns boolean language sql stable security invoker set search_path='' as $$select private.can_read_reviews()$$;
revoke all on function public.can_read_reviews() from public,anon;
grant execute on function public.can_read_reviews() to authenticated;
create policy read_eligible on public.reviews for select to authenticated using ((select private.can_read_reviews()));
create policy write_own on public.reviews for insert to authenticated with check(author_id=(select auth.uid()));
create policy edit_own on public.reviews for update to authenticated using(author_id=(select auth.uid())) with check(author_id=(select auth.uid()));
create policy delete_own on public.reviews for delete to authenticated using(author_id=(select auth.uid()));
create policy report_other on public.review_reports for insert to authenticated with check(reporter_id=(select auth.uid()) and exists(select 1 from public.reviews r where r.id=review_id and r.author_id<>(select auth.uid())));

alter table public.reviews
  add column if not exists nickname text check (char_length(nickname) between 1 and 24),
  add column if not exists rating smallint check (rating between 1 and 5);
grant insert(nickname,rating), update(rating) on public.reviews to authenticated;
