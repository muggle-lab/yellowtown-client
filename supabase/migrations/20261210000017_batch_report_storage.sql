-- 매일 아침 Slack 리포트를 보낼 때 그날 배치 결과(유치원 + 추가모집)를 JSON으로 만들어
-- Storage 공개 버킷 batch-reports/daily/YYYY-MM-DD.json 에 올리고, Slack 메시지 끝에 상세 화면 링크를 붙인다.
-- Supabase Storage는 HTML을 text/plain + sandbox로 내려주므로 화면(HTML)은 별도 정적 호스팅에 두고
-- ?d=YYYY-MM-DD 로 그날 JSON을 불러와 그린다. 화면 주소는 private.batch_report_settings('viewer_url').
-- 업로드 키는 vault 'yellowtown_storage_secret_key'. 업로드가 실패해도 Slack 리포트는 링크 없이 그대로 보낸다.

-- 운영에는 처음에 수동으로 만들었다. 새 환경에서도 같은 상태가 되도록 마이그레이션에 포함한다.
insert into storage.buckets(id, name, public) values ('batch-reports','batch-reports',true)
on conflict (id) do nothing;

create table private.batch_report_settings (key text primary key, value text not null);
revoke all on private.batch_report_settings from public, anon, authenticated;

create function private.batch_report_json(day_kst date) returns jsonb
language sql stable set search_path = '' as $$
  with runs as (
    select * from private.kindergarten_sync_runs
    where finished_at >= (day_kst::timestamp at time zone 'Asia/Seoul')
      and finished_at < ((day_kst + time '06:10') at time zone 'Asia/Seoul')
  ), regions as (
    select distinct on (t.district) t.district, t.fetched, t.error_code, t.institutions, r.name
    from runs t join private.kindergarten_sync_regions r using (district)
    order by t.district, t.finished_at desc, t.id desc
  ), items as (
    select g.name as region, i->>'change' as change
    from regions g cross join jsonb_array_elements(g.institutions) i where g.error_code is null
  ), missing as (
    select g.name as region, k.disclosure->>'name' as name
    from regions g join public.kindergartens k on k.disclosure->>'district' = g.district
    where g.error_code is null and g.institutions is not null
      and not exists (select 1 from jsonb_array_elements(g.institutions) i where (i->>'code')::uuid = k.code)
  ), rec_day as (
    select * from private.recruitment_sync_days where run_day = day_kst
  )
  select jsonb_build_object(
    'day', day_kst,
    'generated_at', now(),
    'kg', jsonb_build_object(
      'processed', (select count(*) from regions),
      'ok', (select count(*) from regions where error_code is null),
      'failed', coalesce((select jsonb_agg(name order by name) from regions where error_code is not null), '[]'),
      'tries', (select count(error_code) from runs),
      'fetched', (select coalesce(sum(fetched), 0) from regions where error_code is null),
      'added', (select count(*) from items where change = 'added'),
      'updated', (select count(*) from items where change = 'updated'),
      'no_detail', (select count(*) from regions where error_code is null and institutions is null),
      'db_total', (select count(*) from public.kindergartens),
      'all_regions', (select count(*) from private.kindergarten_sync_regions),
      'synced_regions', (select count(*) from private.kindergarten_sync_regions where last_success is not null),
      'missing', coalesce((select jsonb_agg(jsonb_build_array(name, region) order by region, name) from missing), '[]'),
      'regions', coalesce((select jsonb_agg(jsonb_build_object(
          'name', g.name, 'n', g.fetched, 'err', g.error_code is not null,
          'insts', coalesce((select jsonb_agg(jsonb_build_array(i->>'name',
              case i->>'change' when 'added' then 'a' when 'updated' then 'u' else '' end) order by i->>'name')
            from jsonb_array_elements(g.institutions) i), '[]')) order by g.name)
        from regions g), '[]')),
    'rec', jsonb_build_object(
      'day', (select to_jsonb(d) - 'started_at' from rec_day d),
      'changes', coalesce((select jsonb_agg(jsonb_build_array(c.name, c.change, c.old_period, c.new_period, g.name) order by c.name)
        from private.recruitment_sync_changes c
        left join public.kindergartens k on k.code = c.code
        left join private.kindergarten_sync_regions g on g.district = k.disclosure->>'district'
        where c.run_day = day_kst), '[]'),
      'all', coalesce((select jsonb_agg(jsonb_build_array(k.disclosure->>'name', g.name,
          r.starts_on - day_kst, r.ends_on - day_kst, k.disclosure->>'operator'))
        from public.kindergarten_recruitments r
        join public.kindergartens k on k.code = r.kindergarten_code
        left join private.kindergarten_sync_regions g on g.district = k.disclosure->>'district'
        where r.school_year = coalesce((select school_year from rec_day),
                                       (select max(school_year) from public.kindergarten_recruitments))), '[]'))
  );
$$;

-- 그날 JSON을 batch-reports/daily/YYYY-MM-DD.json 으로 올린다(덮어쓰기). 성공하면 true.
create function private.upload_batch_report(day_kst date) returns boolean
language plpgsql set search_path = '' as $$
declare
  key text;
  result extensions.http_response;
begin
  select decrypted_secret into strict key from vault.decrypted_secrets where name = 'yellowtown_storage_secret_key';
  perform set_config('http.curlopt_timeout_ms', '20000', true);
  select * into result from extensions.http((
    'POST',
    'https://zykviymtkudfsxogtfez.supabase.co/storage/v1/object/batch-reports/daily/' || to_char(day_kst, 'YYYY-MM-DD') || '.json',
    array[extensions.http_header('apikey', key), extensions.http_header('Authorization', 'Bearer ' || key),
          extensions.http_header('x-upsert', 'true'), extensions.http_header('cache-control', 'max-age=300')],
    'application/json; charset=utf-8',
    private.batch_report_json(day_kst)::text)::extensions.http_request);
  return result.status = 200;
exception when others then
  return false;
end $$;
revoke all on function private.batch_report_json(date), private.upload_batch_report(date) from public, anon, authenticated;

create or replace function private.send_kindergarten_slack(is_test boolean default false) returns integer
language plpgsql set search_path = '' as $$
declare
  day_kst date := (now() at time zone 'Asia/Seoul')::date;
  endpoint text;
  message text;
  viewer text;
  uploaded boolean;
  result extensions.http_response;
begin
  if is_test then
    message := '노란동네 배치 알림 연결 테스트입니다. 매일 오전 6시 10분(한국 시간)에 전국 유치원 수집 결과를 이 채널로 보냅니다.';
  else
    insert into private.kindergarten_slack_reports(report_day) values(day_kst)
      on conflict do nothing;
    if not found then return null; end if;
    message := private.kindergarten_report_text(day_kst) || coalesce(private.recruitment_report_text(day_kst), '');
    -- JSON은 항상 올리고, 화면 주소가 설정돼 있을 때만 링크 줄을 붙인다.
    uploaded := private.upload_batch_report(day_kst);
    select value into viewer from private.batch_report_settings where key = 'viewer_url';
    if viewer is not null then
      message := message || E'\n\n' || case when uploaded
        then '<' || viewer || '?d=' || to_char(day_kst, 'YYYY-MM-DD') || '|📊 상세 결과 보기 (지역별 기관 · 추가모집 전체 목록)>'
        else '⚠️ 상세 결과 데이터를 올리지 못했습니다' end;
    end if;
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
