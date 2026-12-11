create table private.kindergarten_publication_period(checked_on date primary key, period text not null);
revoke all on private.kindergarten_publication_period from public,anon,authenticated;
create or replace function private.sync_kindergarten_region() returns void
language plpgsql set search_path = '' as $$
declare
  region private.kindergarten_sync_regions;
  api_key text;
  page integer := 1;
  fetched integer := 0;
  response extensions.http_response;
  payload jsonb;
  record jsonb;
  document jsonb;
  groups jsonb;
  lat double precision;
  lon double precision;
  seen uuid[] := '{}';
  code uuid;
  phase text;
begin
  select * into region from private.kindergarten_sync_regions
    where next_run <= now() order by next_run, district limit 1 for update skip locked;
  if not found then return; end if;
  begin
    select decrypted_secret into strict api_key from vault.decrypted_secrets
      where name = 'yellowtown_kinder_api_key';
    perform set_config('http.curlopt_timeout_ms','15000',true);
    select period into phase from private.kindergarten_publication_period
      where checked_on = (now() at time zone 'Asia/Seoul')::date;
    if phase is null then
      select * into response from extensions.http_get('https://e-childschoolinfo.moe.go.kr/openApi/openApiList.do');
      if response.status <> 200 then raise exception 'period lookup failed'; end if;
      select max(m[1]) into phase from regexp_matches(response.content,
        '<option value="([0-9]{4}[12])">[0-9]{4}년', 'g') m;
      if phase is null then raise exception 'publication period unavailable'; end if;
      insert into private.kindergarten_publication_period values ((now() at time zone 'Asia/Seoul')::date,phase)
        on conflict (checked_on) do nothing;
    end if;
    loop
      select * into response from extensions.http_get(
        'https://e-childschoolinfo.moe.go.kr/api/notice/basicInfo2.do',
        jsonb_build_object('key',api_key,'sidoCode',region.province,
          'sggCode',region.district,'timing',phase,'currentPage',page,'pageCnt',100));
      if response.status <> 200 then raise exception 'upstream HTTP failure'; end if;
      payload := response.content::jsonb;
      if payload->>'status' is distinct from 'SUCCESS' or
          jsonb_typeof(payload->'kinderInfo') is distinct from 'array' then
        raise exception 'invalid upstream response';
      end if;
      for record in select value from jsonb_array_elements(payload->'kinderInfo') loop
        code := (record->>'kindercode')::uuid;
        if code is null or code = any(seen) or nullif(trim(record->>'kindername'),'') is null
            or coalesce(record->>'pbnttmng','') !~ '^[0-9]{4}[12]$' then
          raise exception 'invalid or repeated record';
        end if;
        seen := array_append(seen,code);
        if phase is not null and phase <> record->>'pbnttmng' then raise exception 'mixed periods'; end if;
        lat := case when record->>'lttdcdnt' ~ '^[0-9]+(\.[0-9]+)?$' then (record->>'lttdcdnt')::float8 end;
        lon := case when record->>'lngtcdnt' ~ '^[0-9]+(\.[0-9]+)?$' then (record->>'lngtcdnt')::float8 end;
        if lat is null or lon is null or lat not between 33 and 39 or lon not between 124 and 132 then
          lat := null; lon := null;
        end if;
        select jsonb_agg(jsonb_build_object('label',label,
          'capacity',case when record->>cap ~ '^\d+$' then (record->>cap)::int end,
          'classes',case when record->>cls ~ '^\d+$' then (record->>cls)::int end,
          'children',case when record->>kids ~ '^\d+$' then (record->>kids)::int end) order by n)
        into groups from (values (1,'만 3세','ag3fpcnt','clcnt3','ppcnt3'),(2,'만 4세','ag4fpcnt','clcnt4','ppcnt4'),
          (3,'만 5세','ag5fpcnt','clcnt5','ppcnt5'),(4,'혼합','mixfpcnt','mixclcnt','mixppcnt'),
          (5,'특수','spcnfpcnt','shclcnt','shppcnt')) g(n,label,cap,cls,kids);
        document := jsonb_build_object('kindercode',code,'name',trim(record->>'kindername'),
          'address',coalesce(record->>'addr',''),'operator',coalesce(record->>'establish',''),
          'hours',coalesce(record->>'opertime',''),'timing',phase,'latitude',lat,'longitude',lon,
          'district',region.district,'phone',coalesce(record->>'telno',''),
          'basic',jsonb_strip_nulls(jsonb_build_object('홈페이지',record->>'hpaddr','설립일',record->>'edate',
            '개원일',record->>'odate','팩스',record->>'faxno','교육청',record->>'officeedu',
            '교육지원청',record->>'subofficeedu','대표자',record->>'rppnname','원장',record->>'ldgrname')),
          'enrollment',jsonb_build_object('capacity',case when record->>'prmstfcnt' ~ '^\d+$'
            then (record->>'prmstfcnt')::int end,'groups',groups));
        insert into public.kindergartens as k(code, disclosure) values(code, document)
        on conflict on constraint kindergartens_pkey do update
          set disclosure = coalesce(k.disclosure,'{}') || excluded.disclosure
          where coalesce(k.disclosure->>'timing','') <= phase
            and k.disclosure is distinct from (coalesce(k.disclosure,'{}') || excluded.disclosure);
        fetched := fetched + 1;
      end loop;
      exit when jsonb_array_length(payload->'kinderInfo') < 100;
      page := page + 1;
    end loop;
    if fetched = 0 and coalesce(region.last_count,0)>0 then raise exception 'unexpected empty district'; end if;
    update private.kindergarten_sync_regions set last_success=now(),last_count=fetched,last_error=null,
      next_run=date_trunc('day',now() at time zone 'Asia/Seoul') at time zone 'Asia/Seoul'
        + (case when region.last_success is null then 1 + mod(region.district::int,7) else 7 end)*interval '1 day'
      where district=region.district;
  exception when others then
    -- HTTP errors can contain the credential-bearing URL. Store only SQLSTATE.
    update private.kindergarten_sync_regions set last_error=sqlstate,next_run=now()+interval '1 hour'
      where district=region.district;
  end;
end $$;
update private.kindergarten_sync_regions set next_run=now() where last_error is not null;
