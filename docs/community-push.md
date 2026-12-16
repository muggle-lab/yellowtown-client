# 동네 이야기 댓글 푸시 개발안

2026-12-16 · 개발·운영 서버 댓글·답글 자동 발송 활성화

운영은 community-push-prod 계정으로 FCM validate_only 및 빈 대기열 호출을 검증했다. 운영 인증서는 2027-12-16 13:44 KST 만료 전에 교체한다. 실기기 수신은 별도 확인이 필요하다.

## 수신 규칙과 인수 테스트

글쓴이 A, 최상위 댓글 작성자 B, 그 댓글에 답한 C, 다른 회원 D를 가정한다. 수신 동의한 기기에서 아래 결과를 확인한다. 각 행은 독립적으로 실행한다.

| 새 활동 | 수신자 | 알림 문구 |
|---|---|---|
| B가 A 글에 댓글 | A | 내 글에 새 댓글이 달렸어요. |
| A가 자기 글에 댓글 | 없음 | — |
| C가 B 댓글에 답글 | B만 | 내 댓글에 답글이 달렸어요. |
| A가 B 댓글에 답글 | B만 | 내 댓글에 답글이 달렸어요. |
| D가 C의 답글을 선택해 답글 | C만 | 내 댓글에 답글이 달렸어요. |
| B가 자기 댓글에 답글 | 없음 | — |
| A 글의 A 댓글에 B가 답글 | A에게 답글 알림 1건 | 내 댓글에 답글이 달렸어요. |
| A가 B를 차단했거나 B가 A를 차단한 상태에서 B가 A 글에 댓글 | 없음 | — |
| 등록 실패, 롤백, 수정, 삭제, 기존 데이터 이관 | 없음 | — |

제목은 ‘동네 이야기’로 통일한다. 잠금 화면에 닉네임, 동네, 글·댓글 내용은 표시하지 않는다. 좋아요, 같은 글의 다른 참여자 알림, 알림함, 글별 음소거는 후속 범위로 둔다.

## 1. 답글 대상 보존

- lib/community/post_detail.dart에서 최상위 댓글과 답글 모두 답글 쓰기를 제공한다. 현재 parentId는 선택한 답글의 부모로 치환된다. 표시용 parent_id는 유지하고 실제 선택한 _replyTo?.id를 reply_to_comment_id로 함께 전달한다.
- lib/community/community_data.dart의 API와 메모리 구현, lib/community/supabase_community_api.dart의 addComment, 테스트 대역을 함께 변경한다.
- supabase/migrations/20261211114900_community_posts.sql의 private.prepare_community_comment가 부모를 정규화한 뒤 새 AFTER INSERT 트리거에서 검증한다. 최상위는 두 값 모두 NULL이다. 답글 대상은 같은 글에 존재하며 대상 ID 또는 그 부모 ID가 parent_id와 일치해야 한다. 서버가 대상 행에서 작성자를 구한다. 클라이언트가 수신자 ID를 지정할 수 없게 한다.
- 직접 대상 삭제 시 기존 대화가 연쇄 삭제되지 않도록 새 참조는 ON DELETE SET NULL로 두고 발송 전 대상이 사라지면 취소한다. 기존 parent_id 삭제 규칙은 유지한다. 구버전에서 직접 대상 없이 들어온 답글은 저장하되 오발송 방지를 위해 푸시는 생략한다. 과거 행은 소급 발송하지 않는다.

## 2. 발송 처리

1. Supabase 비공개 스키마에 기기 등록, 계정별 댓글·답글 설정, 발송 대기열을 둔다. 앱에는 본인 설정과 기기 등록·해제용 인증 함수만 제공한다. 사용자 ID는 인증 세션에서 가져온다.
2. community_comments INSERT 후 같은 트랜잭션에서 본인을 제외하고 대기열에 기록한다. 새 댓글 ID와 기기 등록 세대 조합은 유일해야 한다. 네트워크 호출은 별도 Edge Function에서 수행한다. 발송 장애가 댓글 등록을 막지 않도록 한다.
3. 작업자가 대기 행을 잠금과 만료 시간이 있는 방식으로 선점한다. 전송 직전에 글·상위 댓글·직접 대상·새 댓글 존재 여부, 수신자의 열람 가능 여부, 양방향 user_blocks, 탈퇴, 설정과 기기 소유권을 다시 확인한다. 기존 community_feed와 community_comment_list는 조회자가 차단한 작성자만 거른다. 서버 작업에서는 수신자 기준 검사를 명시한다.
4. Firebase Cloud Messaging(FCM)을 Android와 iOS 공통 발송 경로로 사용한다. 이벤트와 기기별로 성공을 기록하고 실패한 기기만 재시도한다. 일시 오류는 1분, 5분, 30분 후 재시도하고 무효 토큰은 폐기한다. 응답 유실에 대비해 앱에서도 event_id로 중복 처리를 방지한다. 토큰과 본문은 로그에서 제외한다.
5. 발송 중지 스위치와 대기 시간, 성공·실패·제외 사유별 집계를 둔다. 중지 기간의 오래된 알림은 재개 시 일괄 발송하지 않는다.

## 3. Flutter 수신과 이동

- 기존 ‘알림 받기’는 커뮤니티 오픈 안내 신청이다. 댓글 알림 동의와 분리한다. 댓글과 답글은 기본으로 켜되 기존 설정을 유지한다. OS 권한이 있으면 자동 등록하고, 없으면 첫 글 또는 댓글 등록 후 OS 권한만 한 번 요청한다. 거절해도 글쓰기를 유지하고 설정에서 다시 켤 수 있게 한다.
- 로그인, 앱 재시작, 토큰 갱신 시 설치별 등록을 동기화한다. 계정 전환 시 이전 연결을 교체하고 로그아웃·탈퇴 시 해제한다. 여러 기기는 활성 기기당 한 번씩 받는다. 오프라인 로그아웃 후에도 이전 계정 알림으로 새 계정에서 글이 열리지 않게 등록 세대를 검증한다.
- 데이터에는 event_id, kind(post_comment 또는 comment_reply), post_id, comment_id, 기기 등록 세대만 담는다. 앱 실행 중 같은 상세 화면이면 댓글을 갱신하고 배너를 생략한다. 다른 화면에서는 앱 배너 하나만 표시한다.
- 백그라운드·종료 상태에서 탭하면 세션 복원 후 community_feed에서 ID로 글을 다시 읽고 상세 화면에서 새 댓글로 스크롤한다. 삭제된 댓글이면 글에서 안내하고 글도 볼 수 없으면 목록에서 ‘더 이상 볼 수 없는 글이에요’로 안내한다.

## 4. 출시 순서와 검증

- [x] yellowtown-e4967에 Android와 iOS 앱 등록, 개발 서버 발송 전용 계정 연결, FCM validate_only 성공
- [ ] iOS APNs 키와 실기기 프로비저닝 확인
- [ ] 서버 변경을 발송 중지 상태로 먼저 적용한다. 위 표 외에 다른 글·다른 댓글 묶음으로 위조한 대상 거절, 구버전 저장, 발송 직전 차단·삭제, 타인 토큰 조회 불가를 DB 테스트로 검증한다.
- [ ] 개발 환경에서 자동 발송으로 동시 실행, 일부 기기 실패, 재시도, 무효 토큰 정리와 전송 중지 동작을 확인한다.
- [ ] test/community_test.dart에 답글의 답글 선택 및 알림 탭 이동을 추가한다. Android·iOS 실기기에서 권한 거절, 유형별 해제, 두 계정 교체, 다중 기기, 앱 실행·백그라운드·종료 상태를 검증한다.
- [ ] 기기 토큰 처리 및 삭제 기준을 개인정보 안내와 대조한다. 앱 배포 후 테스트 계정으로 수신을 확인하고 오발송 시 작업자를 중지한다.

## 5. Firebase 단일 프로젝트 운영

1. Firebase 프로젝트 yellowtown-e4967(320249370997)에서 Android와 iOS 모두 com.mugglelab.yellowtown을 사용한다. 공개 클라이언트 설정은 lib/community/push_firebase_options.dart에서 읽는다. 별도의 Firebase 빌드 인자는 필요 없다. 같은 플랫폼에서는 개발·운영 앱이 서로 덮어써지므로 환경 변경 후 첫 실행 때 기존 FCM 토큰을 폐기한다. 서버는 전송 데이터에 environment를 넣고 앱은 환경과 기기 등록 세대가 일치할 때만 처리한다. 이미 OS에 전달된 알림은 회수할 수 없다.
2. 개발은 기본 flutter run으로 실행한다. 운영은 --dart-define=APP_ENV=prod로 빌드하면 푸시 등록이 기본으로 켜진다. 등록을 중지하려면 --dart-define=ENABLE_PROD_PUSH=false를 추가한다. 새 앱에서 답글을 작성할 때 reply_to_comment_id를 사용하므로 앱 출시 전 운영 마이그레이션이 필요하다.
3. 각 Supabase 프로젝트의 FCM_SERVICE_ACCOUNT에는 같은 Firebase 프로젝트의 community-push-dev 또는 community-push-prod 서비스 계정 JSON을 저장한다. 개발용 계정은 cloudmessaging.messages.create 권한만 부여했다. Firebase 권한의 범위는 프로젝트 전체이므로 개발·운영 기기 토큰은 각자의 DB에만 보관한다. iOS는 Firebase 콘솔의 Cloud Messaging에서 APNs 인증 키와 Apple 개발자 프로파일을 확인해야 한다.
4. 개발 서버의 community-push는 댓글·답글 알림이 대기열에 추가되면 저장 확정 직후 발송을 요청한다. 1분마다 재시도 시점이 된 건, 1분 이상 미처리된 건과 만료 기록만 확인한다. 두 경로 모두 Vault의 community_push_url과 community_push_secret으로 함수를 호출한다. 호출 키는 함수의 COMMUNITY_PUSH_SECRET과 일치해야 한다.
5. 개발·운영 서버의 COMMUNITY_PUSH_ENABLED는 true다. 중지할 때는 예약 작업도 함께 비활성화한다. 발송 없이 FCM 연결만 확인하려면 해당 환경의 함수에 x-push-secret과 x-validate-only 헤더(true)를 넣어 POST한다.
6. 운영 활성화 시 Vault에 community_push_url(함수 전체 URL)과 community_push_secret(동일한 호출 비밀값)을 등록한 후 supabase/community-push-cron.sql을 한 번 적용한다. 중단할 때는 COMMUNITY_PUSH_ENABLED를 false로 바꾸고 예약 작업도 비활성화한다. 대기 1시간이 지난 건은 건너뛰고 작업 기록은 작업자 실행 시 24시간 이후 정리한다. 전송 후 응답이 유실되면 재시도에서 재전송될 수 있다.

## 6. 회귀 검증

- 새 임시 PostgreSQL 데이터베이스에서만 `psql -d <empty_database> -f supabase/tests/community_push.sql`을 실행한다. 테스트는 최소 의존 스키마와 역할을 생성한 뒤 롤백한다.
- `flutter test test/community_test.dart`로 직접 답글 대상, 알림으로 연 글의 대상 댓글 스크롤, 새 댓글 갱신을 확인한다.
- `deno check supabase/functions/community-push/index.ts`로 발송 함수를 검사한다.
