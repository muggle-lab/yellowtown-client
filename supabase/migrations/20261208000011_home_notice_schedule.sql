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
