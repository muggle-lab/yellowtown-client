revoke select (kindergarten_code, body, created_at, nickname, rating)
  on public.reviews from anon;
alter policy read_eligible on public.reviews to authenticated
  using ((select private.can_read_reviews()));
create or replace function public.can_read_reviews() returns boolean
language sql stable security invoker set search_path = ''
as $$select private.can_read_reviews()$$;
