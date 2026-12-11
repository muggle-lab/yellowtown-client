-- Slack 배치 리포트를 한 메시지 분량으로 줄인다.
-- 기관 이름은 신규·변경·미조회 기관만 보여주고, 처리 지역은 시도별 한 줄로 요약한다.
-- "미조회"는 DB에 그 지역으로 저장돼 있지만 이번 수집 응답에 없던 기관이다(폐원·이전 가능성).
create or replace function private.kindergarten_report_text(day_kst date) returns text
language sql stable set search_path = '' as $$
  with runs as (
    select * from private.kindergarten_sync_runs
    where finished_at >= (day_kst::timestamp at time zone 'Asia/Seoul')
      and finished_at < ((day_kst + time '06:10') at time zone 'Asia/Seoul')
  ), regions as (
    select distinct on (t.district) t.district, t.fetched, t.error_code, t.institutions, r.name,
      split_part(r.name, ' ', 1) as sido,
      coalesce(nullif(substr(r.name, length(split_part(r.name, ' ', 1)) + 2), ''), r.name) as gu
    from runs t join private.kindergarten_sync_regions r using (district)
    order by t.district, t.finished_at desc, t.id desc
  ), items as (
    select g.name as region, i->>'name' as name, i->>'change' as change
    from regions g cross join jsonb_array_elements(g.institutions) i
    where g.error_code is null
  ), missing as (
    select g.name as region, k.disclosure->>'name' as name
    from regions g join public.kindergartens k on k.disclosure->>'district' = g.district
    where g.error_code is null and g.institutions is not null
      and not exists (select 1 from jsonb_array_elements(g.institutions) i
                      where (i->>'code')::uuid = k.code)
  ), notable as (
    select row_number() over (order by kind, region, name) as rn, count(*) over () as total,
      format('• [%s] %s — %s', kind,
        replace(replace(replace(name, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), region) as line
    from (
      select case change when 'added' then '신규' else '수정' end as kind, region, name
        from items where change in ('added', 'updated')
      union all
      select '미조회', region, name from missing
    ) x
  ), stats as (
    select
      (select count(*) from regions) as processed,
      (select count(*) from regions where error_code is null) as ok,
      (select string_agg(name, ', ' order by name) from regions where error_code is not null) as failed,
      (select count(error_code) from runs) as tries,
      (select coalesce(sum(fetched), 0) from regions where error_code is null) as fetched,
      (select count(*) from items where change = 'added') as added,
      (select count(*) from items where change = 'updated') as updated,
      (select count(*) from missing) as missing,
      (select count(*) from regions where error_code is null and institutions is null) as no_detail,
      (select count(*) from public.kindergartens) as db_total,
      (select count(*) from private.kindergarten_sync_regions) as all_regions,
      (select count(*) from private.kindergarten_sync_regions where last_success is not null) as synced_regions
  ), by_sido as (
    select sido, format('%s — %s', sido, string_agg(
        gu || ' ' || case when error_code is null then fetched::text else '실패' end, ', ' order by gu)) as line
    from regions group by sido
  )
  select format(E'*노란동네 · 유치원 배치* %s 06:10 KST\n%s\n조회 기관 %s곳 — 기존 DB 기관 %s곳 (정보 변경 %s곳) · 신규 추가 %s곳\nDB에 있는데 이번에 조회 안 됨 %s곳\nDB 전체 %s곳 · 수집 완료 시군구 %s/%s곳%s\n\n*신규·변경·미조회 기관*\n%s\n\n*처리 지역* (지역명 뒤 숫자는 조회 기관 수)\n%s',
    to_char(day_kst, 'YYYY-MM-DD'),
    case
      when s.processed = 0 then '⚠️ 오늘 처리된 지역이 없습니다'
      when s.failed is null then format('✅ %s/%s개 지역 성공 · 실패 시도 %s회', s.ok, s.processed, s.tries)
      else format('⚠️ %s/%s개 지역 성공 · 실패 %s (1시간 뒤 재시도)', s.ok, s.processed, s.failed)
    end,
    to_char(s.fetched, 'FM999,999,990'),
    to_char(s.fetched - s.added, 'FM999,999,990'), s.updated, s.added,
    s.missing,
    to_char(s.db_total, 'FM999,999,990'), s.synced_regions, s.all_regions,
    case when s.no_detail > 0 then format(E'\n(기관별 기록이 없는 지역 %s곳은 신규·변경·미조회 집계에서 빠짐)', s.no_detail) else '' end,
    coalesce((select string_agg(line, E'\n' order by rn) from notable where rn <= 20)
      || coalesce((select format(E'\n외 %s곳', max(total) - 20) from notable having max(total) > 20), ''),
      '없음'),
    coalesce((select string_agg(line, E'\n' order by sido) from by_sido), '없음'))
  from stats s;
$$;
revoke all on function private.kindergarten_report_text(date) from public, anon, authenticated;
