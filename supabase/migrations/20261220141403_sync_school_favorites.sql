-- Keep inactive rows so stale device backups cannot resurrect removed favorites.
create table public.school_favorites (
  user_id uuid not null references auth.users(id) on delete cascade,
  kindergarten_code uuid not null,
  active boolean not null default true,
  saved_at timestamptz not null default now(),
  primary key (user_id, kindergarten_code)
);
alter table public.school_favorites enable row level security;
revoke all on public.school_favorites from public, anon, authenticated;
grant select, insert, update on public.school_favorites to authenticated;
create policy own_favorites on public.school_favorites
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Old catalog codes are retained even when a school temporarily leaves the catalog.
create function public.sync_school_favorites(
  owner_id uuid, legacy_codes uuid[] default '{}',
  changes jsonb default '{}'::jsonb
) returns jsonb language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null or owner_id is distinct from auth.uid() then
    raise exception 'Account changed' using errcode = '42501';
  end if;
  -- Both clients pass oldest first. Import never overwrites a deliberate change.
  insert into public.school_favorites(user_id, kindergarten_code, saved_at)
  select owner_id, code, now() - (cardinality(legacy_codes) - seq) * interval '1 millisecond'
  from unnest(legacy_codes) with ordinality as legacy(code,seq)
  order by code on conflict do nothing;

  insert into public.school_favorites(user_id, kindergarten_code, active)
  select owner_id, key::uuid, value::boolean from jsonb_each_text(changes)
  order by key
  on conflict (user_id, kindergarten_code) do update
    set active = excluded.active, saved_at = now();

  return (select coalesce(jsonb_agg(kindergarten_code order by saved_at, kindergarten_code),'[]'::jsonb)
    from public.school_favorites where user_id=owner_id and active);
end;
$$;
revoke all on function public.sync_school_favorites(uuid,uuid[],jsonb) from public, anon;
grant execute on function public.sync_school_favorites(uuid,uuid[],jsonb) to authenticated;
