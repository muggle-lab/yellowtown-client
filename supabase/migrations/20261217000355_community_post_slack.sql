-- 새 글만 큐에 넣는다. 전송 전에 삭제하면 큐에서도 제거된다.
create table private.community_post_slack_queue (
  post_id uuid primary key references public.community_posts(id) on delete cascade,
  queued_at timestamptz not null default clock_timestamp(),
  attempts integer not null default 0,
  last_error text,
  sent_at timestamptz
);
alter table private.community_post_slack_queue enable row level security;
create index community_post_slack_pending on private.community_post_slack_queue(queued_at) where sent_at is null;
revoke all on private.community_post_slack_queue from public, anon, authenticated;

create function private.queue_community_post_slack() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.community_post_slack_queue(post_id) values (new.id) on conflict do nothing;
  return null;
end $$;
create trigger queue_community_post_slack after insert on public.community_posts
for each row execute function private.queue_community_post_slack();

create function private.community_post_slack_text(target uuid) returns text
language sql stable set search_path = '' as $$
  select format(E'노란동네 · 새 동네 이야기\n%s · %s · %s KST\n%s\n%s',
    c.full_name, p.topic,
    to_char(p.created_at at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI'),
    trim(p.title),
    left(trim(p.body), 500) || case when char_length(trim(p.body)) > 500 then '…' else '' end)
  from public.community_posts p
  join public.communities c on c.id = p.community_id
  where p.id = target;
$$;

create function private.send_community_post_slack() returns integer
language plpgsql set search_path = '' as $$
declare
  endpoint text;
  item record;
  message text;
  result extensions.http_response;
  sent integer := 0;
begin
  if not exists (select 1 from private.community_post_slack_queue where sent_at is null and attempts < 5) then
    return 0;
  end if;
  select decrypted_secret into endpoint from vault.decrypted_secrets
    where name = 'yellowtown_slack_webhook_url';
  if endpoint is null or endpoint !~ '^https://hooks\.slack\.com/services/[A-Za-z0-9/_-]+$' then
    raise exception 'Invalid Slack webhook configuration';
  end if;
  perform set_config('http.curlopt_timeout_ms', '10000', true);
  for item in
    select post_id from private.community_post_slack_queue
    where sent_at is null and attempts < 5
    order by queued_at limit 20
    for update skip locked
  loop
    begin
      message := private.community_post_slack_text(item.post_id);
      if message is null then
        raise exception 'Post not found';
      end if;
      select * into result from extensions.http_post(endpoint, jsonb_build_object(
        'text', '노란동네 · 새 동네 이야기',
        'blocks', jsonb_build_array(jsonb_build_object(
          'type', 'section', 'text', jsonb_build_object('type', 'plain_text', 'text', message)
        ))
      )::text, 'application/json');
      if result.status is distinct from 200 or trim(result.content) is distinct from 'ok' then
        update private.community_post_slack_queue
          set attempts = attempts + 1, last_error = format('Slack HTTP %s', result.status)
          where post_id = item.post_id;
        continue;
      end if;
      update private.community_post_slack_queue set sent_at = clock_timestamp(), attempts = attempts + 1, last_error = null
        where post_id = item.post_id;
      sent := sent + 1;
    exception when others then
      update private.community_post_slack_queue set attempts = attempts + 1, last_error = 'SQLSTATE ' || sqlstate
        where post_id = item.post_id;
    end;
  end loop;
  return sent;
end $$;
revoke all on function private.queue_community_post_slack(), private.community_post_slack_text(uuid), private.send_community_post_slack()
  from public, anon, authenticated;
select cron.schedule('yellowtown-community-post-slack', '* * * * *', 'select private.send_community_post_slack()');
