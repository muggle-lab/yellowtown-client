-- One bounded counter per account and action. Failed writes roll back.
create table private.community_write_limits (
  actor uuid references auth.users(id) on delete cascade,
  action text,
  starts_at timestamptz not null,
  hits integer not null,
  primary key(actor, action)
);
alter table private.community_write_limits enable row level security;
revoke all on private.community_write_limits from public, anon, authenticated;

create function private.enforce_write_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  actor_id uuid := auth.uid();
  cutoff timestamptz := statement_timestamp() - tg_argv[0]::interval;
  total integer;
begin
  if actor_id is null then return null; end if;
  insert into private.community_write_limits as c values
    (actor_id, tg_table_name, statement_timestamp(), 1)
  on conflict (actor, action) do update set
    starts_at = case when c.starts_at <= cutoff then excluded.starts_at else c.starts_at end,
    hits = case when c.starts_at <= cutoff then 1 else c.hits + 1 end
  returning hits into total;
  if total > tg_argv[1]::integer then
    raise sqlstate 'PT429' using message = '작성 횟수를 초과했습니다. 잠시 후 다시 시도해 주세요.';
  end if;
  return null;
end;
$$;
revoke all on function private.enforce_write_limit() from public, anon, authenticated;
create trigger limit_creations after insert on public.community_posts
for each row execute function private.enforce_write_limit('10 minutes','5');
create trigger limit_creations after insert on public.community_comments
for each row execute function private.enforce_write_limit('1 minute','10');
create trigger limit_creations after insert on public.reviews
for each row execute function private.enforce_write_limit('24 hours','5');
