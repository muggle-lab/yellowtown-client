# 노란동네 운영 후기

Flutter 앱은 muggle-lab 조직의 서울 리전 Supabase 프로젝트 yellowtown을 사용한다. 실제 기관의 회원가입, 로그인과 후기 저장은 앱 기본 실행 경로에서 동작한다. 앱에는 프로젝트 URL과 공개 키만 들어간다. 예시 지도는 별도 기기 저장소를 사용한다.

운영 DB에 적용한 yellowtown_shared_reviews 마이그레이션은 [SQL](supabase_reviews.sql)에 있다. 유치원코드 15개를 참조하며 계정 소유권과 열람 권한은 PostgreSQL RLS로 검사한다. 본인 후기가 하나 이상 있어야 다른 후기를 볼 수 있다. 본인 후기 수정·삭제와 타인 후기 신고를 지원한다.

서버 디렉터리의 Express 앱과 Firebase 에뮬레이터는 이전 로컬 시제품이다. 운영 앱은 Supabase에 직접 접속한다.

[Supabase 프로젝트](https://supabase.com/dashboard/project/zykviymtkudfsxogtfez)

카카오 로그인은 Supabase Auth의 Kakao 공급자를 사용한다. 카카오 디벨로퍼스의 REST API 키에는 `https://zykviymtkudfsxogtfez.supabase.co/auth/v1/callback`을 등록하고, Supabase의 Authentication → URL Configuration → Redirect URLs에는 `com.mugglelab.yellowtown://login-callback`을 등록한다. 두 번째 주소를 통해 인증을 끝낸 사용자가 iOS·Android 앱으로 복귀한다.
