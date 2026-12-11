-- 처음학교로 추가모집 목록(selectAddGuidelinesApplicantsList.do)을 매일 한 번 전부 순회해
-- 바뀐 기관만 public.kindergarten_recruitments에 반영한다.
--
-- 흐름
--   1. 05:00~05:59 KST 매분 실행. 한 번에 최대 40페이지(페이지당 10곳)를 받아 그날의 seen 테이블에 쌓는다.
--   2. 마지막 페이지까지 받으면 그때 한 번만 DB와 비교해 신규·기간 변경·목록 제외를 반영한다.
--      중간에 실패하면 받은 페이지는 남기고 다음 분에 이어서 받는다. 하루 10회 실패하면 그날은 포기한다.
--   3. 저장된 모든 추가모집 종료일이 지나면 더 실행하지 않는다.
--
-- 기관 매칭: 목록의 유치원알리미 링크 ittId = public.kindergartens.code.
-- ittId가 없거나 우리 DB에 없는 기관은 건너뛰고 건수만 남긴다.
-- 목록 제외(삭제)는 페이지 밀림으로 인한 오삭제를 막기 위해 이틀 연속 완료된 수집에서 모두 빠지고,
-- 오늘 목록이 기존 행의 90% 이상일 때만 한다.

create table private.recruitment_sync_days (
  run_day date primary key,
  school_year integer,
  next_page integer not null default 1,
  max_page integer,
  no_id integer not null default 0,
  started_at timestamptz not null default clock_timestamp(),
  completed_at timestamptz,
  applied_at timestamptz,
  errors integer not null default 0,
  last_error text,
  rows_seen integer,
  not_in_db integer,
  invalid integer,
  added integer,
  updated integer,
  removed integer
);
create table private.recruitment_sync_seen (
  run_day date not null references private.recruitment_sync_days(run_day) on delete cascade,
  code uuid not null,
  name text not null,
  starts_on date not null,
  ends_on date not null,
  primary key (run_day, code)
);
create table private.recruitment_sync_changes (
  run_day date not null references private.recruitment_sync_days(run_day) on delete cascade,
  code uuid not null,
  name text not null,
  change text not null check (change in ('added', 'updated', 'removed')),
  old_period text,
  new_period text
);
create index on private.recruitment_sync_changes(run_day);
revoke all on private.recruitment_sync_days, private.recruitment_sync_seen, private.recruitment_sync_changes
  from public, anon, authenticated;

create function private.sync_kindergarten_recruitments(pages_per_call integer default 40) returns void
language plpgsql set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Seoul')::date;
  st private.recruitment_sync_days;
  response extensions.http_response;
  body text;
  rows text[];
  piece text;
  dates text[];
  done integer := 0;
  prev_day date;
  existing integer;
begin
  select * into st from private.recruitment_sync_days where run_day = today for update skip locked;
  if not found then
    -- 모든 추가모집이 끝났으면 멈춘다(데이터가 아예 없을 때는 계속 시도).
    if exists (select 1 from public.kindergarten_recruitments)
       and (select max(ends_on) from public.kindergarten_recruitments) < today then
      return;
    end if;
    insert into private.recruitment_sync_days(run_day) values (today) on conflict do nothing;
    select * into st from private.recruitment_sync_days where run_day = today for update skip locked;
    if not found then return; end if;
  end if;
  if st.applied_at is not null or st.errors >= 10 then return; end if;

  perform set_config('http.curlopt_timeout_ms', '15000', true);
  while st.completed_at is null and done < pages_per_call loop
    begin
      select * into response from extensions.http_post(
        'https://www.go-firstschool.go.kr/PAMS_SS/selectAddGuidelinesApplicantsList.do',
        'STATUS_TYPE=ALL&pageIndex=' || st.next_page || coalesce('&SEARCH_AID_YEAR=' || st.school_year, ''),
        'application/x-www-form-urlencoded');
      if response.status <> 200 or position('<tbody>' in response.content) = 0 then
        raise exception 'upstream HTTP failure';
      end if;
      if st.school_year is null then
        st.school_year := substring(response.content from
          'id="SEARCH_AID_YEAR"[^>]*>\s*<option value="([0-9]{4})"')::integer;
        if st.school_year is null then raise exception 'school year unavailable'; end if;
      end if;
      st.max_page := greatest(st.next_page, coalesce((
        select max(m[1]::integer) from regexp_matches(response.content, 'fn_search\(([0-9]+)\)', 'g') m), 1));
      body := substring(response.content from position('<tbody>' in response.content)
        for position('</tbody>' in response.content) - position('<tbody>' in response.content));
      rows := (regexp_split_to_array(body, '<tr>'))[2:];
      if st.next_page = 1 and coalesce(array_length(rows, 1), 0) = 0 then
        raise exception 'unexpected empty list';
      end if;
      foreach piece in array coalesce(rows, '{}') loop
        dates := array(select m[1] from regexp_matches(piece, '([0-9]{4}/[0-9]{2}/[0-9]{2})', 'g') m);
        if substring(piece from 'ittId=([0-9a-f-]{36})') is null or cardinality(dates) <> 2 then
          st.no_id := st.no_id + 1;
          continue;
        end if;
        insert into private.recruitment_sync_seen(run_day, code, name, starts_on, ends_on)
        values (today, substring(piece from 'ittId=([0-9a-f-]{36})')::uuid,
          trim(coalesce(substring(piece from '<td[^>]*>\s*([^<]+)</td>'), '')),
          to_date(dates[1], 'YYYY/MM/DD'), to_date(dates[2], 'YYYY/MM/DD'))
        on conflict (run_day, code) do update
          set name = excluded.name, starts_on = excluded.starts_on, ends_on = excluded.ends_on;
      end loop;
      st.next_page := st.next_page + 1;
      if st.next_page > st.max_page then st.completed_at := clock_timestamp(); end if;
      update private.recruitment_sync_days
        set school_year = st.school_year, next_page = st.next_page, max_page = st.max_page,
            no_id = st.no_id, completed_at = st.completed_at
        where run_day = today;
      done := done + 1;
    exception when others then
      -- 받은 페이지까지는 유지하고 다음 실행에서 이어 받는다. URL 등 민감할 수 있는 메시지 대신 SQLSTATE만 남긴다.
      update private.recruitment_sync_days set errors = errors + 1, last_error = sqlstate where run_day = today;
      return;
    end;
  end loop;
  if st.completed_at is null then return; end if;

  -- 비교·반영 (하루 한 번)
  select count(*) into existing from public.kindergarten_recruitments where school_year = st.school_year;
  select max(run_day) into prev_day from private.recruitment_sync_days
    where run_day < today and applied_at is not null and school_year = st.school_year;

  with s as (
    select v.* from private.recruitment_sync_seen v
    join public.kindergartens k on k.code = v.code
    where v.run_day = today and v.ends_on >= v.starts_on
  ), d as (
    select s.*, r.starts_on as old_start, r.ends_on as old_end, r.kindergarten_code is null as is_new
    from s left join public.kindergarten_recruitments r
      on r.kindergarten_code = s.code and r.school_year = st.school_year
    where r.kindergarten_code is null or (r.starts_on, r.ends_on) is distinct from (s.starts_on, s.ends_on)
  ), up as (
    insert into public.kindergarten_recruitments(kindergarten_code, school_year, starts_on, ends_on)
    select code, st.school_year, starts_on, ends_on from d
    on conflict (kindergarten_code, school_year) do update
      set starts_on = excluded.starts_on, ends_on = excluded.ends_on
    returning 1
  )
  insert into private.recruitment_sync_changes(run_day, code, name, change, old_period, new_period)
  select today, code, name, case when is_new then 'added' else 'updated' end,
    case when not is_new then old_start || '~' || old_end end, starts_on || '~' || ends_on
  from d;

  if prev_day is not null
     and (select count(*) from private.recruitment_sync_seen where run_day = today) >= existing * 0.9 then
    with gone as (
      delete from public.kindergarten_recruitments r
      where r.school_year = st.school_year
        and not exists (select 1 from private.recruitment_sync_seen v where v.run_day = today and v.code = r.kindergarten_code)
        and not exists (select 1 from private.recruitment_sync_seen v where v.run_day = prev_day and v.code = r.kindergarten_code)
      returning r.*
    )
    insert into private.recruitment_sync_changes(run_day, code, name, change, old_period)
    select today, g.kindergarten_code, coalesce(k.disclosure->>'name', ''), 'removed', g.starts_on || '~' || g.ends_on
    from gone g left join public.kindergartens k on k.code = g.kindergarten_code;
  end if;

  update private.recruitment_sync_days t set applied_at = clock_timestamp(),
    rows_seen = (select count(*) from private.recruitment_sync_seen v where v.run_day = today),
    not_in_db = (select count(*) from private.recruitment_sync_seen v where v.run_day = today
                 and not exists (select 1 from public.kindergartens k where k.code = v.code)),
    invalid = (select count(*) from private.recruitment_sync_seen v where v.run_day = today and v.ends_on < v.starts_on),
    added = (select count(*) from private.recruitment_sync_changes c where c.run_day = today and c.change = 'added'),
    updated = (select count(*) from private.recruitment_sync_changes c where c.run_day = today and c.change = 'updated'),
    removed = (select count(*) from private.recruitment_sync_changes c where c.run_day = today and c.change = 'removed')
  where t.run_day = today;

  -- 목록 제외 판단에 전날 것만 필요하므로 오래된 seen은 지운다.
  delete from private.recruitment_sync_seen where run_day < today - 3;
end $$;
revoke all on function private.sync_kindergarten_recruitments(integer) from public, anon, authenticated;

-- 아침 Slack 리포트(06:10 KST)에 붙는 추가모집 섹션.
create function private.recruitment_report_text(day_kst date) returns text
language sql stable set search_path = '' as $$
  with d as (select * from private.recruitment_sync_days where run_day = day_kst),
  c as (
    select row_number() over (order by case change when 'updated' then 1 when 'removed' then 2 else 3 end, name) as rn,
      count(*) over () as total,
      format('• [%s] %s %s', case change when 'added' then '신규' when 'updated' then '기간 변경' else '목록 제외' end,
        replace(replace(replace(name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
        regexp_replace(case change
          when 'updated' then old_period || ' → ' || new_period
          when 'removed' then old_period
          else new_period end, '[0-9]{4}-([0-9]{2})-([0-9]{2})', '\1/\2', 'g')) as line
    from private.recruitment_sync_changes where run_day = day_kst
  )
  select E'\n\n*추가모집 (처음학교로)*\n' || case
    when not exists (select 1 from d) then
      case when (select max(ends_on) from public.kindergarten_recruitments) < day_kst
        then '모든 추가모집 기간이 끝나 수집을 멈췄습니다'
        else '⚠️ 오늘 수집 기록이 없습니다' end
    when (select applied_at from d) is null then
      (select format('⚠️ %s/%s페이지까지 받음 · 오류 %s회 — 오늘 변경은 반영하지 않았습니다',
         next_page - 1, coalesce(max_page::text, '?'), errors) from d)
    else
      (select format(E'✅ %s/%s페이지 · 목록 %s곳 — 신규 %s · 기간 변경 %s · 목록 제외 %s\n매칭 안 됨 %s곳 (기관 코드 없음 %s · 우리 DB에 없는 기관 %s)',
         max_page, max_page, to_char(rows_seen + no_id, 'FM999,990'), added, updated, removed,
         no_id + not_in_db, no_id, not_in_db) from d)
      || coalesce(E'\n' || (select string_agg(line, E'\n' order by rn) from c where rn <= 15), '')
      || coalesce((select format(E'\n외 %s곳', max(total) - 15) from c having max(total) > 15), '')
  end;
$$;
revoke all on function private.recruitment_report_text(date) from public, anon, authenticated;

-- 유치원 배치 리포트 뒤에 추가모집 섹션을 붙여 한 메시지로 보낸다.
create or replace function private.send_kindergarten_slack(is_test boolean default false) returns integer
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
    message := private.kindergarten_report_text(day_kst) || coalesce(private.recruitment_report_text(day_kst), '');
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
revoke all on function private.send_kindergarten_slack(boolean) from public, anon, authenticated;

select cron.schedule('yellowtown-recruitment-sync', '* 20 * * *', 'select private.sync_kindergarten_recruitments()');
