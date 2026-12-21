# 노란동네 운영 후기

Flutter 앱은 muggle-lab 조직의 서울 리전 Supabase 프로젝트 yellowtown을 사용한다. 실제 기관의 회원가입, 로그인과 후기 저장은 앱 기본 실행 경로에서 동작한다. 앱에는 프로젝트 URL과 공개 키만 들어간다. 예시 지도는 별도 기기 저장소를 사용한다.

운영 DB에 적용한 yellowtown_shared_reviews 마이그레이션은 [SQL](migrations/20261130225001_shared_reviews.sql)에 있다. 후기는 `public.kindergartens`의 유치원코드를 참조한다(초기에는 만안구 15곳이었으나 지금은 전국 수집 대상 전체). 계정 소유권과 열람 권한은 PostgreSQL RLS로 검사한다. 본인 후기가 하나 이상 있어야 다른 후기를 볼 수 있다. 본인 후기 수정·삭제와 작성자 차단을 지원한다. 신고용 `review_reports` 테이블은 있지만 현재 앱은 신고를 저장하지 않는다. 이후 변경은 `migrations/`에 있다.

운영 앱은 Supabase에 직접 접속한다.

[Supabase 프로젝트](https://supabase.com/dashboard/project/zykviymtkudfsxogtfez)

iOS의 Apple 로그인은 시스템 인증 창을 사용한다. Apple Developer의 App ID에서 Sign in with Apple을 켜고, Supabase Auth의 Apple 공급자 Client IDs에 번들 ID `com.mugglelab.yellowtown`을 추가한다. Android 브라우저 로그인용 기존 Services ID와 client secret도 유지한다. Apple Services ID의 Return URL은 `https://zykviymtkudfsxogtfez.supabase.co/auth/v1/callback`, Supabase의 앱 복귀 주소는 `com.mugglelab.yellowtown://login-callback`이다. 브라우저용 client secret은 만료 전에 갱신한다.

iOS와 Android의 카카오 로그인은 공식 SDK로 카카오톡을 열고, 카카오톡이 없으면 카카오계정 인증을 사용한다. 카카오디벨로퍼스에서 카카오 로그인과 OpenID Connect를 켜고 네이티브 앱 키에 iOS 번들 ID와 Android 패키지명 `com.mugglelab.yellowtown`, 배포 서명 키 해시를 등록한다. Supabase Auth의 Kakao 공급자 Client IDs에는 브라우저용 REST API 키를 첫 번째로 유지하고 네이티브 앱 키도 추가한다. 앱은 발급받은 ID 토큰을 Supabase 세션으로 교환한다.

## dev 프로젝트

개발·검증용으로 같은 조직의 `yellowtown-dev`(`hlygonavhxobsprxridh`, 서울, 무료 플랜)를 쓴다. [대시보드](https://supabase.com/dashboard/project/hlygonavhxobsprxridh)

- 스키마는 `migrations/`를 그대로 적용한다. 2026-12-11에 빈 DB에서 전체를 재생해 운영과 테이블·함수·정책·크론·권한이 같은 것을 확인했다.
- 데이터는 [seed.sql](seed.sql)(안양시 유치원 62곳과 추가모집)이다. `python3 tool/build_dev_seed.py`로 운영의 공개 기관 정보만 다시 뽑고 `supabase db query --remote=hlygonavhxobsprxridh --yes -f supabase/seed.sql`로 넣는다.
- 의견 보내기 Slack 알림은 dev에서도 매분 실행한다. 외부 API 수집과 후기·동네 이야기 Slack 알림은 꺼 둔다.
- Edge Function `delete-account`, `community-location`을 배포해 두었다. `community-location`의 시크릿 `KAKAO_REST_API_KEY`는 Auth 카카오 공급자의 REST API 키다([동네이야기](community-regions.md#구현-2026-12-11-dev-적용)).
- Auth의 Apple·Kakao 공급자는 운영과 같은 Client ID·secret을 쓴다(2026-12-11 운영 설정을 복사). iOS의 Apple 로그인과 iOS·Android의 카카오 로그인은 네이티브 ID 토큰을 교환하므로 콘솔에 dev 주소를 등록할 필요가 없다. Redirect URL은 `com.mugglelab.yellowtown://login-callback`과 dev 콜백이다. 운영의 Apple secret을 갱신하면 dev에도 같이 넣는다.

## 전국 유치원 기본정보 수집

운영 Supabase의 `yellowtown-kindergarten-sync` 작업은 한국 시간 00:00~05:59에 매분 실행됩니다. 매번 갱신 시각이 지난 시군구 하나를 선택합니다. 첫 수집을 마치면 다음 수집일을 분산하고 이후 7일 간격으로 갱신합니다. 공시 차수는 유치원알리미의 공식 목록에서 하루 한 번 확인하고 기본현황 API의 모든 페이지를 읽습니다.

기관 코드를 기준으로 기본정보와 좌표를 갱신합니다. 개별 지역 수집이 실패하면 해당 트랜잭션을 되돌리고 한 시간 후부터 다음 야간 실행 창에서 재시도합니다. 기존 상세 공시와 리뷰는 유지합니다. 공식 지역 코드 개편 시 `private.kindergarten_sync_regions`의 대상 목록을 대조해야 합니다. 지역 커뮤니티 매핑도 같은 마이그레이션에서 고칩니다([대응 절차](community-regions.md)). 자격 증명은 Supabase Vault의 `yellowtown_kinder_api_key`에 보관합니다.

운영 SQL 편집기에서 마지막 성공 시각, 기관 수, 오류 코드를 확인할 수 있습니다.

```sql
select district, name, last_success, last_count, next_run, last_error
from private.kindergarten_sync_regions
order by last_success nulls first, district;
```

## 새 후기 Slack 알림

[Slack 알림 마이그레이션](migrations/20261210000018_review_slack_notify.sql)은 후기가 등록되면 큐에 넣고, `yellowtown-review-slack` 작업이 매분 Slack으로 보냅니다. 웹훅은 배치 리포트와 같은 Vault의 `yellowtown_slack_webhook_url`을 씁니다. 실패하면 매분 재시도하고 5회 실패하면 멈춥니다.

```sql
select q.*, r.nickname from private.review_slack_queue q
join public.reviews r on r.id = q.review_id
where q.sent_at is null order by q.queued_at;
```

## 동네 이야기 Slack 알림

[마이그레이션](migrations/20261217000355_community_post_slack.sql) 적용 후 새 글마다 기존 후기 채널로 지역, 주제, 등록 시각(KST), 제목과 본문 앞 500자를 보냅니다. 작성자 정보와 사진은 첨부하지 않습니다. 기존 글과 수정, 댓글은 제외하며 발송 전 삭제된 글은 큐에서 제거합니다.

`yellowtown-community-post-slack` 작업은 매분 최대 20건을 처리하고 총 5회까지 시도합니다. dev에서는 비활성화합니다. 실패 내역은 아래 쿼리로 확인합니다.

```sql
select post_id, queued_at, attempts, last_error
from private.community_post_slack_queue
where sent_at is null and attempts > 0 order by queued_at;
```

## 네이버 블로그·카페 검색

[네이버 클라우드 콘솔](https://guide.ncloud-docs.com/docs/apihub-application)의 Application Services → NAVER API HUB → Application에서 이용 신청 후 노란동네 Application을 등록하고 검색 API의 블로그와 카페를 사용한다. 인증 정보에서 발급한 Client ID와 Client Secret은 대상 프로젝트의 Edge Functions → Secrets에서 각각 `NAVER_CLIENT_ID`, `NAVER_CLIENT_SECRET`으로 저장한다. 앱이나 저장소에 넣지 않는다.

`naver-reviews`를 프로젝트별로 배포한다. 함수는 앱의 공개 키로 유치원 코드를 조회하고 유치원명을 큰따옴표로 감싸 검색한다. 같은 이름이 있으면 시·군을 붙이고 같은 시에 중복이 있으면 구까지 붙인다. 학부모 후기 탭 하단에서 네이버 카페 연관 후기 최대 5건과 전체 보기를 확인한다. 카페 최대 30건과 블로그 최대 5건을 동시에 조회하며 전체 탭에서는 두 출처를 번갈아 표시한다. 카페·블로그 필터와 원문 이동도 확인한다. 검색 결과는 별도 저장하지 않는다. [검색 API 약관](https://www.ncloud.com/support/notice/all/2243)에 따라 결과 화면에는 광고를 넣지 않는다.

## 의견 보내기 Slack 알림

각 환경의 Vault에 등록한 `yellowtown_feedback_slack_webhook_url`로만 발송합니다. 의견 본문 전체와 접수 시각(KST)이 전달되므로 채널 접근은 운영자로 제한합니다. 사용자 ID는 전송하지 않으며 사진 첨부는 지원하지 않습니다. dev는 운영과 같은 채널로 발송하며 메시지 제목과 알림 미리보기에 `[DEV]`를 붙입니다. dev 재구축 시 웹훅 등록 전에 `private.feedback_slack_text`와 `private.send_feedback_slack`의 제목에 각각 `[DEV]`를 추가한 후 운영과 같은 주기로 발송 작업을 등록합니다.

`yellowtown-feedback-slack`은 매분 최대 20건씩 처리하고 건당 최대 5회 시도합니다. 실패 내역은 다음 쿼리로 확인합니다.


```sql
select feedback_id, queued_at, attempts, last_error
from private.feedback_slack_queue
where sent_at is null and attempts > 0 order by queued_at;
```
