-- 새 후기가 등록될 때마다 Slack으로 알린다.
--
-- 흐름
--   1. public.reviews INSERT 트리거가 후기 id를 private.review_slack_queue에 넣는다.
--      트리거는 큐에 넣기만 하므로 Slack 장애가 앱의 후기 저장을 막거나 늦추지 않는다.
--   2. pg_cron이 매분 private.send_review_slack()을 실행해 대기 중인 후기를 하나씩 보낸다.
--      실패하면 시도 횟수와 오류를 남기고 다음 분에 다시 보낸다. 5회 실패하면 포기한다.
--      보내기 전에 후기가 삭제되면 큐에서도 같이 지워져 알림이 나가지 않는다.
--
-- 웹훅: 배치 리포트와 같은 vault 'yellowtown_slack_webhook_url' 채널로 보낸다.
-- 메시지에는 유치원·지역·별점·닉네임·본문(최대 500자)만 넣고 작성자 계정 정보는 넣지 않는다.

create table private.review_slack_queue (
  review_id uuid primary key references public.reviews(id) on delete cascade,
  queued_at timestamptz not null default clock_timestamp(),
  attempts integer not null default 0,
  last_error text,
  sent_at timestamptz
);
create index review_slack_pending on private.review_slack_queue(queued_at) where sent_at is null;
revoke all on private.review_slack_queue from public, anon, authenticated;

create function private.queue_review_slack() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.review_slack_queue(review_id) values (new.id) on conflict do nothing;
  return null;
end $$;
create trigger queue_review_slack after insert on public.reviews
for each row execute function private.queue_review_slack();

create function private.review_slack_text(target uuid) returns text
language sql stable set search_path = '' as $$
  with r as (
    select r.*, k.disclosure->>'name' as school, g.name as region
    from public.reviews r
    join public.kindergartens k on k.code = r.kindergarten_code
    left join private.kindergarten_sync_regions g on g.district = k.disclosure->>'district'
    where r.id = target
  ), esc as (
    select r.*,
      replace(replace(replace(coalesce(school, '이름 없는 기관'), '&', '&amp;'), '<', '&lt;'), '>', '&gt;') as school_e,
      replace(replace(replace(coalesce(nickname, '닉네임 없음'), '&', '&amp;'), '<', '&lt;'), '>', '&gt;') as nick_e,
      replace(replace(replace(
        case when char_length(trim(body)) > 500 then left(trim(body), 500) || '…' else trim(body) end,
        '&', '&amp;'), '<', '&lt;'), '>', '&gt;') as body_e
    from r
  )
  select format(E'*노란동네 · 새 후기* %s\n*%s*%s\n작성자 %s · %s KST\n>%s',
    case when rating between 1 and 5 then repeat('★', rating) || repeat('☆', 5 - rating) else '' end,
    school_e,
    case when region is not null then ' — ' || region else '' end,
    nick_e,
    to_char(created_at at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI'),
    replace(body_e, E'\n', E'\n>'))
  from esc;
$$;

create function private.send_review_slack() returns integer
language plpgsql set search_path = '' as $$
declare
  endpoint text;
  item record;
  message text;
  result extensions.http_response;
  sent integer := 0;
begin
  if not exists (select 1 from private.review_slack_queue where sent_at is null and attempts < 5) then
    return 0;
  end if;
  select decrypted_secret into endpoint from vault.decrypted_secrets
    where name = 'yellowtown_slack_webhook_url';
  if endpoint is null or endpoint !~ '^https://hooks\.slack\.com/services/[A-Za-z0-9/_-]+$' then
    raise exception 'Invalid Slack webhook configuration';
  end if;
  perform set_config('http.curlopt_timeout_ms', '10000', true);
  for item in
    select review_id from private.review_slack_queue
    where sent_at is null and attempts < 5
    order by queued_at limit 20
    for update skip locked
  loop
    begin
      message := private.review_slack_text(item.review_id);
      if message is null then
        raise exception 'Review not found';
      end if;
      select * into result from extensions.http_post(endpoint, jsonb_build_object('text', message)::text, 'application/json');
      if result.status is distinct from 200 or trim(result.content) is distinct from 'ok' then
        raise exception 'Slack did not acknowledge the message (HTTP %)', result.status;
      end if;
      update private.review_slack_queue set sent_at = clock_timestamp(), attempts = attempts + 1, last_error = null
        where review_id = item.review_id;
      sent := sent + 1;
    exception when others then
      update private.review_slack_queue set attempts = attempts + 1, last_error = left(sqlerrm, 300)
        where review_id = item.review_id;
    end;
  end loop;
  return sent;
end $$;
revoke all on function private.queue_review_slack(), private.review_slack_text(uuid), private.send_review_slack()
  from public, anon, authenticated;
select cron.schedule('yellowtown-review-slack', '* * * * *', 'select private.send_review_slack()');
