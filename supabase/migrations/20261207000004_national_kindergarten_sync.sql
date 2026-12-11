-- Each invocation commits one district. Reviews keep their original institution IDs.
create extension if not exists http with schema extensions;
create extension if not exists pg_cron;
create table private.kindergarten_sync_regions (
  district text primary key,
  province text not null,
  name text not null,
  next_run timestamptz not null default now(),
  last_success timestamptz,
  last_count integer,
  last_error text
);
revoke all on private.kindergarten_sync_regions from public, anon, authenticated;

-- Seed from the Ministry's sidoSigunguCode.do export.
insert into private.kindergarten_sync_regions (district, province, name) values
('11140','11','서울특별시 중구'),
('11620','11','서울특별시 관악구'),
('11230','11','서울특별시 동대문구'),
('11260','11','서울특별시 중랑구'),
('11380','11','서울특별시 은평구'),
('11545','11','서울특별시 금천구'),
('11590','11','서울특별시 동작구'),
('11680','11','서울특별시 강남구'),
('11110','11','서울특별시 종로구'),
('11170','11','서울특별시 용산구'),
('11215','11','서울특별시 광진구'),
('11470','11','서울특별시 양천구'),
('11410','11','서울특별시 서대문구'),
('11440','11','서울특별시 마포구'),
('11200','11','서울특별시 성동구'),
('11305','11','서울특별시 강북구'),
('11650','11','서울특별시 서초구'),
('11710','11','서울특별시 송파구'),
('11740','11','서울특별시 강동구'),
('11290','11','서울특별시 성북구'),
('11320','11','서울특별시 도봉구'),
('11350','11','서울특별시 노원구'),
('11500','11','서울특별시 강서구'),
('11530','11','서울특별시 구로구'),
('11560','11','서울특별시 영등포구'),
('12870','12','전남광주통합특별시 신안군'),
('12110','12','전남광주통합특별시 목포시'),
('12760','12','전남광주통합특별시 화순군'),
('12210','12','전남광주통합특별시 동구'),
('12240','12','전남광주통합특별시 서구'),
('12270','12','전남광주통합특별시 남구'),
('12300','12','전남광주통합특별시 북구'),
('12330','12','전남광주통합특별시 광산구'),
('12710','12','전남광주통합특별시 담양군'),
('12720','12','전남광주통합특별시 곡성군'),
('12730','12','전남광주통합특별시 구례군'),
('12740','12','전남광주통합특별시 고흥군'),
('12750','12','전남광주통합특별시 보성군'),
('12770','12','전남광주통합특별시 장흥군'),
('12780','12','전남광주통합특별시 강진군'),
('12790','12','전남광주통합특별시 해남군'),
('12800','12','전남광주통합특별시 영암군'),
('12810','12','전남광주통합특별시 무안군'),
('12820','12','전남광주통합특별시 함평군'),
('12830','12','전남광주통합특별시 영광군'),
('12840','12','전남광주통합특별시 장성군'),
('12850','12','전남광주통합특별시 완도군'),
('12860','12','전남광주통합특별시 진도군'),
('12190','12','전남광주통합특별시 광양시'),
('12170','12','전남광주통합특별시 나주시'),
('12150','12','전남광주통합특별시 순천시'),
('12130','12','전남광주통합특별시 여수시'),
('26710','26','부산광역시 기장군'),
('26170','26','부산광역시 동구'),
('26410','26','부산광역시 금정구'),
('26530','26','부산광역시 사상구'),
('26380','26','부산광역시 사하구'),
('26440','26','부산광역시 강서구'),
('26260','26','부산광역시 동래구'),
('26290','26','부산광역시 남구'),
('26200','26','부산광역시 영도구'),
('26470','26','부산광역시 연제구'),
('26230','26','부산광역시 부산진구'),
('26320','26','부산광역시 북구'),
('26140','26','부산광역시 서구'),
('26350','26','부산광역시 해운대구'),
('26500','26','부산광역시 수영구'),
('26110','26','부산광역시 중구'),
('27260','27','대구광역시 수성구'),
('27720','27','대구광역시 군위군'),
('27200','27','대구광역시 남구'),
('27290','27','대구광역시 달서구'),
('27170','27','대구광역시 서구'),
('27710','27','대구광역시 달성군'),
('27140','27','대구광역시 동구'),
('27230','27','대구광역시 북구'),
('27110','27','대구광역시 중구'),
('28290','28','인천광역시 검단구'),
('28275','28','인천광역시 서해구'),
('28155','28','인천광역시 영종구'),
('28125','28','인천광역시 제물포구'),
('28720','28','인천광역시 옹진군'),
('28710','28','인천광역시 강화군'),
('28245','28','인천광역시 계양구'),
('28237','28','인천광역시 부평구'),
('28200','28','인천광역시 남동구'),
('28185','28','인천광역시 연수구'),
('28177','28','인천광역시 미추홀구'),
('30110','30','대전광역시 동구'),
('30170','30','대전광역시 서구'),
('30230','30','대전광역시 대덕구'),
('30200','30','대전광역시 유성구'),
('30140','30','대전광역시 중구'),
('31140','31','울산광역시 남구'),
('31200','31','울산광역시 북구'),
('31710','31','울산광역시 울주군'),
('31170','31','울산광역시 동구'),
('31110','31','울산광역시 중구'),
('36110','36','세종특별자치시 세종특별자치시'),
('41287','41','경기도 고양시 일산서구'),
('41800','41','경기도 연천군'),
('41630','41','경기도 양주시'),
('41273','41','경기도 안산시 단원구'),
('41210','41','경기도 광명시'),
('41117','41','경기도 수원시 영통구'),
('41550','41','경기도 안성시'),
('41820','41','경기도 가평군'),
('41670','41','경기도 여주시'),
('41650','41','경기도 포천시'),
('41610','41','경기도 광주시'),
('41570','41','경기도 김포시'),
('41480','41','경기도 파주시'),
('41463','41','경기도 용인시 기흥구'),
('41430','41','경기도 의왕시'),
('41250','41','경기도 동두천시'),
('41830','41','경기도 양평군'),
('41170','41','경기도 안양시'),
('41131','41','경기도 성남시 수정구'),
('41450','41','경기도 하남시'),
('41113','41','경기도 수원시 권선구'),
('41290','41','경기도 과천시'),
('41410','41','경기도 군포시'),
('41465','41','경기도 용인시 수지구'),
('41500','41','경기도 이천시'),
('41171','41','경기도 안양시 만안구'),
('41285','41','경기도 고양시 일산동구'),
('41591','41','경기도 화성시 만세구'),
('41593','41','경기도 화성시 효행구'),
('41595','41','경기도 화성시 병점구'),
('41597','41','경기도 화성시 동탄구'),
('41310','41','경기도 구리시'),
('41133','41','경기도 성남시 중원구'),
('41111','41','경기도 수원시 장안구'),
('41150','41','경기도 의정부시'),
('41360','41','경기도 남양주시'),
('41370','41','경기도 오산시'),
('41390','41','경기도 시흥시'),
('41461','41','경기도 용인시 처인구'),
('41192','41','경기도 부천시 원미구'),
('41194','41','경기도 부천시 소사구'),
('41196','41','경기도 부천시 오정구'),
('41110','41','경기도 수원시'),
('41115','41','경기도 수원시 팔달구'),
('41130','41','경기도 성남시'),
('41135','41','경기도 성남시 분당구'),
('41173','41','경기도 안양시 동안구'),
('41220','41','경기도 평택시'),
('41271','41','경기도 안산시 상록구'),
('41281','41','경기도 고양시 덕양구'),
('43113','43','충청북도 청주시 흥덕구'),
('43111','43','충청북도 청주시 상당구'),
('43800','43','충청북도 단양군'),
('43770','43','충청북도 음성군'),
('43720','43','충청북도 보은군'),
('43740','43','충청북도 영동군'),
('43745','43','충청북도 증평군'),
('43760','43','충청북도 괴산군'),
('43730','43','충청북도 옥천군'),
('43112','43','충청북도 청주시 서원구'),
('43150','43','충청북도 제천시'),
('43114','43','충청북도 청주시 청원구'),
('43750','43','충청북도 진천군'),
('43130','43','충청북도 충주시'),
('44770','44','충청남도 서천군'),
('44131','44','충청남도 천안시 동남구'),
('44230','44','충청남도 논산시'),
('44180','44','충청남도 보령시'),
('44200','44','충청남도 아산시'),
('44800','44','충청남도 홍성군'),
('44270','44','충청남도 당진시'),
('44825','44','충청남도 태안군'),
('44810','44','충청남도 예산군'),
('44790','44','충청남도 청양군'),
('44710','44','충청남도 금산군'),
('44250','44','충청남도 계룡시'),
('44210','44','충청남도 서산시'),
('44150','44','충청남도 공주시'),
('44133','44','충청남도 천안시 서북구'),
('44760','44','충청남도 부여군'),
('47111','47','경상북도 포항시 남구'),
('47210','47','경상북도 영주시'),
('47290','47','경상북도 경산시'),
('47820','47','경상북도 청도군'),
('47113','47','경상북도 포항시 북구'),
('47730','47','경상북도 의성군'),
('47280','47','경상북도 문경시'),
('47170','47','경상북도 안동시'),
('47190','47','경상북도 구미시'),
('47130','47','경상북도 경주시'),
('47770','47','경상북도 영덕군'),
('47760','47','경상북도 영양군'),
('47940','47','경상북도 울릉군'),
('47750','47','경상북도 청송군'),
('47150','47','경상북도 김천시'),
('47230','47','경상북도 영천시'),
('47250','47','경상북도 상주시'),
('47110','47','경상북도 포항시'),
('47930','47','경상북도 울진군'),
('47900','47','경상북도 예천군'),
('47840','47','경상북도 성주군'),
('47920','47','경상북도 봉화군'),
('47850','47','경상북도 칠곡군'),
('47830','47','경상북도 고령군'),
('48240','48','경상남도 사천시'),
('48120','48','경상남도 창원시'),
('48170','48','경상남도 진주시'),
('48840','48','경상남도 남해군'),
('48125','48','경상남도 창원시 마산합포구'),
('48129','48','경상남도 창원시 진해구'),
('48890','48','경상남도 합천군'),
('48870','48','경상남도 함양군'),
('48850','48','경상남도 하동군'),
('48740','48','경상남도 창녕군'),
('48730','48','경상남도 함안군'),
('48330','48','경상남도 양산시'),
('48310','48','경상남도 거제시'),
('48250','48','경상남도 김해시'),
('48220','48','경상남도 통영시'),
('48820','48','경상남도 고성군'),
('48123','48','경상남도 창원시 성산구'),
('48880','48','경상남도 거창군'),
('48270','48','경상남도 밀양시'),
('48121','48','경상남도 창원시 의창구'),
('48860','48','경상남도 산청군'),
('48720','48','경상남도 의령군'),
('48127','48','경상남도 창원시 마산회원구'),
('50110','50','제주특별자치도 제주시'),
('50130','50','제주특별자치도 서귀포시'),
('51190','51','강원특별자치도 태백시'),
('51750','51','강원특별자치도 영월군'),
('51110','51','강원특별자치도 춘천시'),
('51810','51','강원특별자치도 인제군'),
('51770','51','강원특별자치도 정선군'),
('51150','51','강원특별자치도 강릉시'),
('51210','51','강원특별자치도 속초시'),
('51790','51','강원특별자치도 화천군'),
('51130','51','강원특별자치도 원주시'),
('51170','51','강원특별자치도 동해시'),
('51830','51','강원특별자치도 양양군'),
('51820','51','강원특별자치도 고성군'),
('51800','51','강원특별자치도 양구군'),
('51780','51','강원특별자치도 철원군'),
('51760','51','강원특별자치도 평창군'),
('51720','51','강원특별자치도 홍천군'),
('51230','51','강원특별자치도 삼척시'),
('51730','51','강원특별자치도 횡성군'),
('52140','52','전북특별자치도 익산시'),
('52720','52','전북특별자치도 진안군'),
('52190','52','전북특별자치도 남원시'),
('52790','52','전북특별자치도 고창군'),
('52180','52','전북특별자치도 정읍시'),
('52750','52','전북특별자치도 임실군'),
('52111','52','전북특별자치도 전주시 완산구'),
('52113','52','전북특별자치도 전주시 덕진구'),
('52800','52','전북특별자치도 부안군'),
('52770','52','전북특별자치도 순창군'),
('52730','52','전북특별자치도 무주군'),
('52710','52','전북특별자치도 완주군'),
('52210','52','전북특별자치도 김제시'),
('52130','52','전북특별자치도 군산시'),
('52740','52','전북특별자치도 장수군');

create function private.sync_kindergarten_region() returns void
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
    loop
      select * into response from extensions.http_get(
        'https://e-childschoolinfo.moe.go.kr/api/notice/basicInfo2.do',
        jsonb_build_object('key',api_key,'sidoCode',region.province,
          'sggCode',region.district,'currentPage',page,'pageCnt',100));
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
        phase := record->>'pbnttmng';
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
revoke all on function private.sync_kindergarten_region() from public, anon, authenticated;
-- 00:00–05:59 KST. The first sweep and retries use available slots.
select cron.schedule('yellowtown-kindergarten-sync','* 15-20 * * *','select private.sync_kindergarten_region()');
