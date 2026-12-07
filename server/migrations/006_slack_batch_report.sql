create table private.kindergarten_sync_runs (
  id bigint generated always as identity primary key,
  finished_at timestamptz not null default clock_timestamp(),
  district text not null references private.kindergarten_sync_regions(district),
  fetched integer,
  error_code text
);
create index on private.kindergarten_sync_runs(finished_at);
create table private.kindergarten_slack_reports (
  report_day date primary key,
  delivered_at timestamptz not null default clock_timestamp()
);
revoke all on private.kindergarten_sync_runs, private.kindergarten_slack_reports from public, anon, authenticated;

create function private.log_kindergarten_sync() returns trigger
language plpgsql set search_path = '' as $$
begin
  insert into private.kindergarten_sync_runs(district, fetched, error_code)
  values (new.district, case when new.last_error is null then new.last_count end, new.last_error);
  return null;
end $$;
create trigger log_kindergarten_sync after update of last_error on private.kindergarten_sync_regions
for each row execute function private.log_kindergarten_sync();

create function private.kindergarten_report_text(day_kst date) returns text
language sql stable set search_path = '' as $$
  with runs as (
    select * from private.kindergarten_sync_runs
    where finished_at >= (day_kst::timestamp at time zone 'Asia/Seoul')
      and finished_at < ((day_kst + time '06:10') at time zone 'Asia/Seoul')
  ), latest as (
    select distinct on (district) district, fetched, error_code
    from runs order by district, finished_at desc, id desc
  )
  select format(E'*노란동네 · 전국 유치원 배치 결과*\n%s (한국 시간)\n처리 지역 %s곳 · 최종 성공 %s곳 · 최종 실패 %s곳\n성공 지역에서 조회한 기관 %s곳 · 실패 시도 %s회\n재시도 대상: %s',
    to_char(day_kst,'YYYY-MM-DD'), count(*),count(*) filter(where error_code is null),
    count(error_code),coalesce(sum(fetched),0),(select count(error_code) from runs),
    coalesce(string_agg(r.name, ', ' order by r.name) filter(where error_code is not null),'없음'))
  from latest join private.kindergarten_sync_regions r using(district);
$$;

create function private.send_kindergarten_slack(is_test boolean default false) returns integer
language plpgsql set search_path = '' as $$
declare
  day_kst date := (now() at time zone 'Asia/Seoul')::date;
  endpoint text;
  message text;
  result extensions.http_response;
begin
  if is_test then
    message := '노란동네 배치 알림 연결 테스트입니다. 매일 오전 6시 10분(한국 시간)에 전국 유치원 수집 결과를 이 채널로 보냅니다.';
  else
    insert into private.kindergarten_slack_reports(report_day) values(day_kst)
      on conflict do nothing;
    if not found then return null; end if;
    message := private.kindergarten_report_text(day_kst);
  end if;
  select decrypted_secret into strict endpoint from vault.decrypted_secrets
    where name='yellowtown_slack_webhook_url';
  if endpoint !~ '^https://hooks\.slack\.com/services/[A-Za-z0-9/_-]+$' then
    raise exception 'Invalid Slack webhook configuration';
  end if;
  begin
    perform set_config('http.curlopt_timeout_ms','10000',true);
    select * into result from extensions.http_post(endpoint, jsonb_build_object('text',message)::text,'application/json');
  exception when others then
    raise exception 'Slack request failed (%)',sqlstate;
  end;
  if result.status is distinct from 200 or trim(result.content) is distinct from 'ok' then
    raise exception 'Slack did not acknowledge the message (HTTP %)',result.status;
  end if;
  return result.status;
end $$;
revoke all on function private.log_kindergarten_sync(),private.kindergarten_report_text(date),
  private.send_kindergarten_slack(boolean) from public,anon,authenticated;
select cron.schedule('yellowtown-kindergarten-slack','10 21 * * *','select private.send_kindergarten_slack()');
