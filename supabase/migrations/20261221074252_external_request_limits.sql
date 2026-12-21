create table private.external_request_limits (
  kind text primary key,
  started timestamptz not null,
  hits integer not null
);
alter table private.external_request_limits enable row level security;
revoke all on private.external_request_limits from public, anon, authenticated;

create function public.reserve_external_request(p_kind text, p_actor uuid default null)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  t timestamptz := statement_timestamp();
  ceiling integer := case p_kind when 'lookup' then 120 when 'verify' then 30 when 'search' then 240 end;
begin
  if ceiling is null or (p_kind = 'verify') <> (p_actor is not null) then
    return false;
  end if;
  if p_actor is not null then
    insert into private.community_write_limits as c values(p_actor,'location_verify',t,1)
    on conflict(actor,action) do update set
      starts_at = case when c.starts_at <= t - interval '1 hour' then t else c.starts_at end,
      hits = case when c.starts_at <= t - interval '1 hour' then 1 else c.hits+1 end
    where c.starts_at <= t - interval '1 hour' or c.hits < 5;
    if not found then return false; end if;
  end if;
  insert into private.external_request_limits as c values(p_kind,t,1)
  on conflict(kind) do update set
    started = case when c.started <= t - interval '1 minute' then t else c.started end,
    hits = case when c.started <= t - interval '1 minute' then 1 else c.hits+1 end
  where c.started <= t - interval '1 minute' or c.hits < ceiling;
  if not found then
    raise sqlstate 'PT429' using message = 'External API quota reached';
  end if;
  return true;
end;
$$;
revoke all on function public.reserve_external_request(text,uuid) from public, anon, authenticated;
grant execute on function public.reserve_external_request(text,uuid) to service_role;
