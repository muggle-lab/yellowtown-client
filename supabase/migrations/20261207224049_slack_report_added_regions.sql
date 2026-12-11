-- 운영 DB 마이그레이션 기록(supabase_migrations.schema_migrations)에서 복원
create or replace function private.kindergarten_report_text(day_kst date) returns text
language sql stable set search_path = '' as $$
  with previous_report as (
    select max(report_day) as day from private.kindergarten_slack_reports where report_day < day_kst
  ), runs as (
    select days.day, s.*
    from (values (day_kst), ((select day from previous_report))) as days(day)
    join private.kindergarten_sync_runs s
      on s.finished_at >= (days.day::timestamp at time zone 'Asia/Seoul')
     and s.finished_at < ((days.day + time '06:10') at time zone 'Asia/Seoul')
  ), latest as (
    select distinct on (day, district) day, district, fetched, error_code
    from runs order by day, district, finished_at desc, id desc
  )
  select format(E'*노란동네 · 전국 유치원 배치 결과*\n%s (한국 시간)\n처리 지역 %s곳 · 최종 성공 %s곳 · 최종 실패 %s곳\n성공 지역에서 조회한 기관 %s곳 · 실패 시도 %s회\n재시도 대상: %s\n%s',
    to_char(day_kst,'YYYY-MM-DD'), count(*), count(*) filter (where t.error_code is null),
    count(t.error_code), coalesce(sum(t.fetched),0), (select count(error_code) from runs where day = day_kst),
    coalesce(string_agg(r.name, ', ' order by r.name) filter (where t.error_code is not null),'없음'),
    case when (select day from previous_report) is null then '추가 지역: 첫 보고로 비교 대상 없음'
    else format(E'%s 보고 대비\n추가된 처리 지역: %s\n추가된 최종 성공 지역: %s',
      to_char((select day from previous_report),'YYYY-MM-DD'),
      coalesce(string_agg(r.name, ', ' order by r.name) filter (where p.district is null),'없음'),
      coalesce(string_agg(r.name, ', ' order by r.name) filter (
        where t.error_code is null and (p.district is null or p.error_code is not null)),'없음'))
    end)
  from latest t
  join private.kindergarten_sync_regions r on r.district = t.district
  left join latest p on p.district = t.district and p.day = (select day from previous_report)
  where t.day = day_kst;
$$;
