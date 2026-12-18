-- Guests can read review content without account identifiers.
grant select (kindergarten_code, body, created_at, nickname, rating)
  on public.reviews to anon;
alter policy read_eligible on public.reviews to anon, authenticated using (true);

-- Keep older signed-in clients compatible.
create or replace function public.can_read_reviews() returns boolean
language sql stable security invoker set search_path = '' as $$select true$$;
