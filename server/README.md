# 노란동네 운영 후기

Flutter 앱은 muggle-lab 조직의 서울 리전 Supabase 프로젝트 yellowtown을 사용한다. 실제 기관의 회원가입, 로그인과 후기 저장은 앱 기본 실행 경로에서 동작한다. 앱에는 프로젝트 URL과 공개 키만 들어간다. 예시 지도는 별도 기기 저장소를 사용한다.

운영 DB에 적용한 yellowtown_shared_reviews 마이그레이션은 [SQL](supabase_reviews.sql)에 있다. 후기는 `public.kindergartens`의 유치원코드를 참조한다(초기에는 만안구 15곳이었으나 지금은 전국 수집 대상 전체). 계정 소유권과 열람 권한은 PostgreSQL RLS로 검사한다. 본인 후기가 하나 이상 있어야 다른 후기를 볼 수 있다. 본인 후기 수정·삭제와 작성자 차단을 지원한다. 신고용 `review_reports` 테이블은 있지만 현재 앱은 신고를 저장하지 않는다. 이후 변경은 `migrations/`에 있다.

서버 디렉터리의 Express 앱과 Firebase 에뮬레이터는 이전 로컬 시제품이다. 운영 앱은 Supabase에 직접 접속한다.

[Supabase 프로젝트](https://supabase.com/dashboard/project/zykviymtkudfsxogtfez)

iOS의 Apple 로그인은 시스템 인증 창을 사용한다. Apple Developer의 App ID에서 Sign in with Apple을 켜고, Supabase Auth의 Apple 공급자 Client IDs에 번들 ID `com.mugglelab.yellowtown`을 추가한다. Android 브라우저 로그인용 기존 Services ID와 client secret도 유지한다. Apple Services ID의 Return URL은 `https://zykviymtkudfsxogtfez.supabase.co/auth/v1/callback`, Supabase의 앱 복귀 주소는 `com.mugglelab.yellowtown://login-callback`이다. 브라우저용 client secret은 만료 전에 갱신한다.

iOS와 Android의 카카오 로그인은 공식 SDK로 카카오톡을 열고, 카카오톡이 없으면 카카오계정 인증을 사용한다. 카카오디벨로퍼스에서 카카오 로그인과 OpenID Connect를 켜고 네이티브 앱 키에 iOS 번들 ID와 Android 패키지명 `com.mugglelab.yellowtown`, 배포 서명 키 해시를 등록한다. Supabase Auth의 Kakao 공급자 Client IDs에는 브라우저용 REST API 키를 첫 번째로 유지하고 네이티브 앱 키도 추가한다. 앱은 발급받은 ID 토큰을 Supabase 세션으로 교환한다.

## 전국 유치원 기본정보 수집

운영 Supabase의 `yellowtown-kindergarten-sync` 작업은 한국 시간 00:00~05:59에 매분 실행됩니다. 매번 갱신 시각이 지난 시군구 하나를 선택합니다. 첫 수집을 마치면 다음 수집일을 분산하고 이후 7일 간격으로 갱신합니다. 공시 차수는 유치원알리미의 공식 목록에서 하루 한 번 확인하고 기본현황 API의 모든 페이지를 읽습니다.

기관 코드를 기준으로 기본정보와 좌표를 갱신합니다. 개별 지역 수집이 실패하면 해당 트랜잭션을 되돌리고 한 시간 후부터 다음 야간 실행 창에서 재시도합니다. 기존 상세 공시와 리뷰는 유지합니다. 공식 지역 코드 개편 시 `private.kindergarten_sync_regions`의 대상 목록을 대조해야 합니다. 자격 증명은 Supabase Vault의 `yellowtown_kinder_api_key`에 보관합니다.

운영 SQL 편집기에서 마지막 성공 시각, 기관 수, 오류 코드를 확인할 수 있습니다.

```sql
select district, name, last_success, last_count, next_run, last_error
from private.kindergarten_sync_regions
order by last_success nulls first, district;
```

## 새 후기 Slack 알림

[018 마이그레이션](migrations/018_review_slack_notify.sql)은 후기가 등록되면 큐에 넣고, `yellowtown-review-slack` 작업이 매분 Slack으로 보냅니다. 웹훅은 배치 리포트와 같은 Vault의 `yellowtown_slack_webhook_url`을 씁니다. 실패하면 매분 재시도하고 5회 실패하면 멈춥니다.

```sql
select q.*, r.nickname from private.review_slack_queue q
join public.reviews r on r.id = q.review_id
where q.sent_at is null order by q.queued_at;
```
