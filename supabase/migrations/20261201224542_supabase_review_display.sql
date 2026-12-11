alter table public.reviews
  add column if not exists nickname text check (char_length(nickname) between 1 and 24),
  add column if not exists rating smallint check (rating between 1 and 5);
grant insert(nickname,rating) on public.reviews to authenticated;
