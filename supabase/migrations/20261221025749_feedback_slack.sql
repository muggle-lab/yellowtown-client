-- 새 의견만 큐에 넣는다. 전송 전에 삭제하면 큐에서도 제거된다.
create table private.feedback_slack_queue (
  feedback_id uuid primary key references public.app_feedback(id) on delete cascade,
  queued_at timestamptz not null default clock_timestamp(),
  attempts integer not null default 0,
  last_error text,
  sent_at timestamptz
);
alter table private.feedback_slack_queue enable row level security;
create index feedback_slack_pending on private.feedback_slack_queue(queued_at) where sent_at is null;
revoke all on private.feedback_slack_queue from public, anon, authenticated;

create function private.queue_feedback_slack() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.feedback_slack_queue(feedback_id) values (new.id) on conflict do nothing;
  return null;
end $$;
create trigger queue_feedback_slack after insert on public.app_feedback
for each row execute function private.queue_feedback_slack();

create function private.feedback_slack_text(target uuid) returns text
language sql stable set search_path = '' as $$
  select format(E'💌 노란동네 · 새로운 의견이 도착했어요\n%s KST\n\n%s\n\n%s',
    to_char(created_at at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI'),
    body, case when photo is null then '첨부 사진 없음' else '📎 첨부 사진 1장' end)
  from public.app_feedback where id = target;
$$;

create function private.send_feedback_slack() returns integer
language plpgsql set search_path = '' as $$
declare
  endpoint text;
  item record;
  message text;
  result extensions.http_response;
  sent integer := 0;
begin
  if not exists (select 1 from private.feedback_slack_queue where sent_at is null and attempts < 5) then
    return 0;
  end if;
  select decrypted_secret into endpoint from vault.decrypted_secrets
    where name = 'yellowtown_feedback_slack_webhook_url';
  if endpoint is null or endpoint !~ '^https://hooks\.slack\.com/services/[A-Za-z0-9/_-]+$' then
    raise exception 'Invalid Slack webhook configuration';
  end if;
  perform set_config('http.curlopt_timeout_ms', '10000', true);
  for item in
    select feedback_id from private.feedback_slack_queue
    where sent_at is null and attempts < 5
    order by queued_at limit 20
    for update skip locked
  loop
    begin
      message := private.feedback_slack_text(item.feedback_id);
      if message is null then
        raise exception 'Feedback not found';
      end if;
      select * into result from extensions.http_post(endpoint, jsonb_build_object(
        'text', '노란동네 · 새로운 의견이 도착했어요',
        'blocks', jsonb_build_array(jsonb_build_object(
          'type', 'section', 'text', jsonb_build_object('type', 'plain_text', 'text', message)
        ))
      )::text, 'application/json');
      if result.status is distinct from 200 or trim(result.content) is distinct from 'ok' then
        update private.feedback_slack_queue
          set attempts = attempts + 1, last_error = format('Slack HTTP %s', result.status)
          where feedback_id = item.feedback_id;
        continue;
      end if;
      update private.feedback_slack_queue set sent_at = clock_timestamp(), attempts = attempts + 1, last_error = null
        where feedback_id = item.feedback_id;
      sent := sent + 1;
    exception when others then
      update private.feedback_slack_queue set attempts = attempts + 1, last_error = 'SQLSTATE ' || sqlstate
        where feedback_id = item.feedback_id;
    end;
  end loop;
  return sent;
end $$;
revoke all on function private.queue_feedback_slack(), private.feedback_slack_text(uuid), private.send_feedback_slack()
  from public, anon, authenticated;
-- Only enable delivery in environments with a dedicated webhook.
select cron.schedule('yellowtown-feedback-slack', '* * * * *', 'select private.send_feedback_slack()')
where exists (select from vault.secrets where name = 'yellowtown_feedback_slack_webhook_url');
