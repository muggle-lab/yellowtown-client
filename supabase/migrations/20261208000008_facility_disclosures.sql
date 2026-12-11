create table private.facility_fields(endpoint text primary key, fields jsonb not null);
insert into private.facility_fields values
('building','{"archyy": "건축년도", "floorcnt": "건물층수", "bldgprusarea": "건물전용면적", "grottar": "대지총면적"}'),
('classArea','{"crcnt": "교실수", "clsrarea": "교실면적", "phgrindrarea": "체육장", "hlsparea": "보건/위생공간", "ktchmssparea": "조리실/급식공간", "otsparea": "기타공간"}'),
('schoolBus','{"vhcl_oprn_yn": "차량운영여부", "opra_vhcnt": "운행차량수", "dclr_vhcnt": "신고차량수", "psg9_dclr_vhcnt": "9인승신고차량수", "psg12_dclr_vhcnt": "12인승신고차량수", "psg15_dclr_vhcnt": "15인승신고차량수"}'),
('schoolMeal','{"mlsr_oprn_way_tp_cd": "급식운영방식구분", "cons_ents_nm": "위탁업체명", "al_kpcnt": "전체원아수", "mlsr_kpcnt": "급식원아수", "ntrt_tchr_agmt_yn": "영양교사배치여부", "snge_agmt_ntrt_thcnt": "단독배치영양교사수", "cprt_agmt_ntrt_thcnt": "공동배치영양교사수", "cprt_agmt_itt_nm": "공동배치기관명", "ckcnt": "조리사수", "cmcnt": "조리인력수", "mas_mspl_dclr_yn": "집단급식소신고여부"}'),
('environmentHygiene','{"arql_chk_dt": "실내공기질 점검일자", "arql_chk_rslt_tp_cd": "실내공기질 점검결과", "fxtm_dsnf_trgt_yn": "정기소독 의무대상시설여부", "fxtm_dsnf_chk_dt": "정기소독 점검일자", "fxtm_dsnf_chk_rslt_tp_cd": "정기소독 점검결과", "tp_01": "음용수종류(먹는샘물(생수))", "tp_02": "음용수종류(정수기)", "tp_03": "음용수종류(상수도)", "tp_04": "음용수종류(지하수)", "unwt_qlwt_insc_yn": "지하수사용시 수질 검사여부", "qlwt_insc_dt": "지하수사용시 검사일자", "qlwt_insc_stby_yn": "지하수사용시 검사 결과", "mdst_chk_dt": "미세먼지 검사일자", "mdst_chk_rslt_cd": "미세먼지 검사결과", "ilmn_chk_dt": "조도관리 검사일자", "ilmn_chk_rslt_cd": "조도관리 검사결과"}'),
('safetyEdu','{"fire_avd_yn": "소방대피훈련여부", "fire_avd_dt": "소방대피훈련일자", "gas_ck_yn": "가스점검여부", "gas_ck_dt": "가스점검일자", "fire_safe_yn": "소방안전점검여부", "fire_safe_dt": "소방안전점검일자", "elect_ck_yn": "전기설비점검여부", "elect_ck_dt": "전기설비점검일자", "plyg_ck_yn": "놀이시설 안전검사 대상여부", "plyg_ck_dt": "놀이시설 안전검사 점검일자", "plyg_ck_rs_cd": "놀이시설 안전검사 점검결과", "cctv_ist_yn": "CCTV 설치여부", "cctv_ist_total": "CCTV 총 설치수", "cctv_ist_in": "CCTV 건물 안 설치수", "cctv_ist_out": "CCTV 건물 밖 설치수"}'),
('safetyInstruct','{"pbnt_sem_sc_cd": "학기", "safe_tp_cd1": "생활안전교육", "safe_tp_cd2": "교통안전교육", "safe_tp_cd3": "폭력예방 및 신변보호교육", "safe_tp_cd4": "약물중독예방교육", "safe_tp_cd5": "사이버중독예방교육", "safe_tp_cd6": "재난안전교육", "safe_tp_cd7": "직업안전교육", "safe_tp_cd8": "응급처치교육"}'),
('deductionSociety','{"school_ds_yn": "학교안전공제회 대상여부", "school_ds_en": "학교안전공제회 가입여부", "educate_ds_yn": "교육시설공제 대상여부", "ducate_ds_en": "교육시설공제 가입여부"}'),
('insurance','{"insurance_nm": "가입 보험명", "insurance_en": "대상여부", "insurance_yn": "가입여부", "company1": "업체명1", "company2": "업체명2", "company3": "업체명3"}');
create table private.facility_sync(
  district text references private.kindergarten_sync_regions,
  endpoint text references private.facility_fields,
  next_run timestamptz not null default now(),
  last_error text,
  primary key(district, endpoint)
);
insert into private.facility_sync(district,endpoint)
select district,endpoint from private.kindergarten_sync_regions cross join private.facility_fields;
revoke all on private.facility_sync, private.facility_fields from public,anon,authenticated;

create function private.sync_facilities() returns void
language plpgsql set search_path = '' as $$
declare
  job record;
  api_key text;
  phase text;
  period text;
  page integer;
  response extensions.http_response;
  payload jsonb;
  batch jsonb;
  collected jsonb := '{}';
begin
  select q.district,q.endpoint,r.province,f.fields into job
  from private.facility_sync q join private.kindergarten_sync_regions r using(district)
  join private.facility_fields f using(endpoint)
  where q.next_run <= now() order by q.next_run,q.district,q.endpoint
  limit 1 for update of q skip locked;
  if not found then return; end if;
  begin
    select max(disclosure->>'timing') into phase from public.kindergartens
      where disclosure->>'district'=job.district;
    if phase is not null then
      select decrypted_secret into strict api_key from vault.decrypted_secrets
        where name='yellowtown_kinder_api_key';
      perform set_config('http.curlopt_timeout_ms','15000',true);
      foreach period in array array[phase,case right(phase,1) when '2' then left(phase,4)||'1'
        else (left(phase,4)::int-1)::text||'2' end] loop
        page := 1;
        batch := '{}';
        loop
          select * into response from extensions.http_get(
            'https://e-childschoolinfo.moe.go.kr/api/notice/'||job.endpoint||'.do',
            jsonb_build_object('key',api_key,'sidoCode',job.province,'sggCode',job.district,
              'timing',period,'currentPage',page,'pageCnt',100));
          if response.status <> 200 then raise exception 'HTTP failure'; end if;
          payload := response.content::jsonb;
          if payload->>'status' is distinct from 'SUCCESS' or
            jsonb_typeof(payload->'kinderInfo') is distinct from 'array' then
            raise exception 'invalid facility response';
          end if;
          declare raw jsonb; normalized jsonb; fields jsonb; code text;
          begin
            for raw in select value from jsonb_array_elements(payload->'kinderInfo') loop
              select jsonb_object_agg(lower(key),value) into normalized from jsonb_each(raw);
              code := normalized->>'kindercode';
              if code is null or collected ? code or normalized->>'pbnttmng' is distinct from period then continue; end if;
              select jsonb_object_agg(value,trim(normalized->>key)) into fields
                from jsonb_each_text(job.fields) where nullif(trim(normalized->>key),'') is not null;
              if fields is not null then
                batch := jsonb_set(batch,array[code],coalesce(batch->code,'[]') ||
                  jsonb_build_array(fields || jsonb_build_object('공시차수',period)));
              end if;
            end loop;
          end;
          exit when jsonb_array_length(payload->'kinderInfo') < 100;
          page := page + 1;
          if page > 100 then raise exception 'unexpected pagination'; end if;
        end loop;
        collected := collected || batch;
        exit when not exists(select 1 from public.kindergartens k where
          k.disclosure->>'district'=job.district and not (collected ? k.code::text));
      end loop;
      update public.kindergartens k set disclosure=jsonb_set(k.disclosure,'{disclosures}',
        coalesce(k.disclosure->'disclosures','{}') || jsonb_build_object(job.endpoint,d.value))
        from jsonb_each(collected) d where k.code=d.key::uuid and k.disclosure->>'district'=job.district
        and k.disclosure->'disclosures'->job.endpoint is distinct from d.value;
    end if;
    update private.facility_sync set next_run=now()+interval '7 days',last_error=null
      where district=job.district and endpoint=job.endpoint;
  exception when others then
    update private.facility_sync set next_run=now()+interval '1 hour',last_error=sqlstate
      where district=job.district and endpoint=job.endpoint;
  end;
end $$;
revoke all on function private.sync_facilities() from public,anon,authenticated;
select cron.schedule('yellowtown-facility-sync','5 seconds','select private.sync_facilities()');
