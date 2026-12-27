# 노란동네 (YellowTown)

보호자가 지도에서 전국 유치원을 찾아보고, 공시정보와 다른 보호자의 후기를 읽고, 직접 후기를 남기는 iOS·Android Flutter 앱이다. 번들 ID와 패키지명은 모두 `com.mugglelab.yellowtown`이다.

> **이 문서는 2026-12-11(버전 1.0.1+12, 커밋 `b946641`) 기준이다.** 문서와 코드가 다르면 코드가 맞다. 아래 [사용하지 않는 코드와 오래된 정보](#사용하지-않는-코드와-오래된-정보)에 적힌 내용을 현재 동작의 근거로 삼지 않는다.

## 현재 구현된 기능

### 지도 홈 (`lib/main.dart`)
- 네이버 지도(`flutter_naver_map`)를 사용한다. 실행 시 위치 권한을 요청하고, 5초 안에 현재 위치를 받으면 그 위치에서 지도를 연다. 권한이 없거나 위치를 받지 못하면 안양시 만안구에서 연다.
- 마커는 **유치원만** 표시한다. 보이는 지도 범위의 위도·경도로 Supabase `kindergartens`를 200건씩 나눠 조회한다. 지도를 움직이면 **현 지도에서 검색** 버튼이 나타난다.
- 추가모집 기간인 유치원은 별도 마커와 "추가모집" 라벨로 표시한다(`recruitment_dates.dart`, 한국 날짜 기준 마지막 날까지 포함).
- 상단에 검색바, 공지 배너(`admission_notice.dart`, `home_notice` 뷰), 프로필 버튼, 현재 위치 버튼이 있다.
- 마커 이미지는 반드시 번들 에셋을 쓴다. `fromByteArray`나 `fromWidget`을 쓰면 iOS에서 크래시가 난다. 자세한 이유는 `main.dart`의 주석에 있다. `test/asset_references_test.dart`가 에셋 선언 여부를 검사한다.

### 검색 (`lib/institution_search.dart`)
- 전국 유치원의 코드, 이름, 주소 색인을 1000건씩 받아 5분 동안 캐시하고 기기에서 필터링한다. 입력하기 전에는 요청하지 않는다.
- 최근 검색어는 기기(SharedPreferences)에 저장한다. 좌표가 없는 유치원도 검색해 상세를 열 수 있다.

### 기관 상세 시트 (`lib/institution_sheet.dart`, `lib/institution_info.dart`)
- 탭 구성은 **한눈에 보기 · 학부모 후기** 두 개다. 한눈에 보기는 원아·학급 현황(충족률) · 기본정보 · 교육·운영 · 시설·환경 섹션을 이어서 보여주고, 위에 고정된 바로가기 버튼으로 각 섹션에 이동한다. 맨 아래 공시정보 섹션에는 출처와 공시차수별 원아 수가 있다.
- 이름 아래에 주소에서 뽑은 시·군·구를 표시한다. 찜 버튼이 있고, 추가모집 중이면 전화 문의 카드를 보여준다.
- 공시 항목(원아·학급 수, 교직원, 통학차량, 급식, 환경위생, 안전점검·교육, 공제회·보험 등)은 `kindergartens.disclosure` JSON에서 읽는다.

### 후기 (`lib/shared_reviews.dart`, `lib/review_editor.dart`)
- 실제 유치원의 후기는 Supabase `reviews` 테이블에 유치원코드(`kindergarten_code`)로 저장한다.
- 로그인하고 **본인 후기가 1건 이상 있어야** 다른 사람의 후기를 볼 수 있다. 서버의 `can_read_reviews` RPC와 RLS가 이를 검사하며, 조건을 만족하지 않으면 잠금 화면을 보여준다. 네이버 연관 후기는 로그인이나 후기 작성 없이도 볼 수 있다.
- 후기는 본문(필수)과 별점 1~5(선택)로 작성한다. 본인 후기는 수정·삭제할 수 있다. 다른 사람의 후기는 작성자를 차단할 수 있으며, 차단한 작성자의 후기는 `visible_reviews` 뷰에서 제외된다.
- **신고하기는 확인 시트와 완료 안내만 띄운다.** 현재 앱은 신고 내용을 서버에 저장하지 않는다. DB에 `review_reports` 테이블이 있지만 앱이 여기에 쓰지 않는다.
- 작성자 닉네임은 첫 글자만 남기고 나머지를 `*`로 가린 상태로 저장·표시한다(`profile_name.dart`).
- 새 후기를 등록하면 Slack 알림이 발송된다. 이 알림은 서버 측 동작이다.

### 로그인과 계정 (`lib/login_screen.dart`, `lib/account_screen.dart`)
- 카카오 로그인은 iOS·Android 모두 네이티브 SDK를 사용한다. 카카오톡이 없으면 카카오계정 인증으로 넘어가며, 받은 ID 토큰을 Supabase 세션으로 교환한다. Apple 로그인은 iOS에서 시스템 인증 창을, Android에서 브라우저 OAuth를 사용한다.
- 이메일 로그인은 숨겨진 기능이다. 로그인 화면의 로고를 3초 동안 길게 누르면 열린다. 테스트·심사용이다.
- 계정 관리 화면에서는 로그인정보, 차단한 사용자 목록과 차단 해제, 로그아웃, 회원탈퇴, 앱 버전을 다룬다. 회원탈퇴는 Edge Function `delete-account`가 처리하며 계정, 후기, 프로필 사진을 삭제한다.

### 프로필 (`lib/profile_screen.dart`, `lib/profile_sheet.dart`, `lib/profile_avatar.dart`)
- 프로필 화면에서 찜한 유치원과 나의 후기를 3건까지 미리 보여준다. 4건 이상이면 **더보기**로 전체 목록에 들어간다.
- 프로필 수정 시트에서는 사진과 닉네임을 함께 수정한다. 닉네임은 2~10자의 한글·영문·숫자다. 사진은 앨범, 카메라, 로그인 계정 사진, 기본 이미지 중에서 고른다. 직접 올린 사진은 Storage `avatars/<uid>/`에 저장하고, 사용자 메타데이터 `profile_image`·`profile_image_url`에 기록한다. 카카오가 갱신하는 `avatar_url`과는 다른 키를 쓴다.
- **찜 목록은 서버가 아니라 기기**(SharedPreferences, 사용자별 키)에 저장한다. 다른 기기와 동기화되지 않는다.

### 기타
- 시작 화면 스플래시(`splash.dart`)와 공통 로딩 인디케이터(`town_loading_indicator.dart`)가 있다. Supabase HTTP 요청이 진행 중이면 로딩 표시를 띄운다.
- 앱은 **라이트 테마로 고정**되어 있다(`main.dart`의 `themeMode: ThemeMode.light`).
- 폰트는 Wanted Sans다. `assets/fonts`에 Pretendard 파일도 있지만 pubspec에는 등록되어 있지 않다.

## 백엔드 (Supabase)

서울 리전의 Supabase 프로젝트 `yellowtown`(`zykviymtkudfsxogtfez`)을 사용한다. 앱에는 URL과 publishable key만 포함한다(`lib/app_env.dart`). 개발용으로 dev 프로젝트 `yellowtown-dev`(`hlygonavhxobsprxridh`)가 따로 있다([supabase/README.md](supabase/README.md#dev-프로젝트)). 운영 앱은 Supabase에 직접 접속하며 별도 API 서버가 없다. 운영 절차는 [supabase/README.md](supabase/README.md)에 있다.

| 구분 | 이름 | 내용 |
|---|---|---|
| 테이블 | `public.kindergartens` | 전국 유치원. `code`, `latitude`, `longitude`, `disclosure`(공시 JSON) |
| 테이블 | `public.kindergarten_recruitments` | 처음학교로 추가모집 기간과 공고 링크 |
| 테이블·뷰 | `public.reviews`, `public.visible_reviews` | 후기. 뷰는 차단한 작성자를 제외한다 |
| 테이블 | `public.user_blocks` | 작성자 차단 |
| 테이블 | `public.review_reports` | 신고용 테이블. 현재 앱은 사용하지 않는다 |
| 테이블·뷰 | `public.notices`, `public.home_notice` | 공지와 홈 배너(게시 기간 적용). 공지 쓰기는 `app_metadata.notice_admin = true`인 계정만 가능하다 |
| RPC | `can_read_reviews` | 본인 후기가 있는지 확인한다 |
| Storage | `avatars`, `batch-reports` | 프로필 사진(본인 폴더만 쓰기 가능), 일일 배치 결과 JSON |
| Edge Function | `delete-account` | 회원탈퇴. `supabase/functions/` |

pg_cron 예약 작업은 다음과 같다. 인증키와 웹훅은 Vault에 보관한다.
- `yellowtown-kindergarten-sync`: 유치원알리미 기본현황을 시군구 단위로 전국 수집한다. 매일 00~05시에 매분 실행한다.
- `yellowtown-facility-sync`: 시설·안전 등 상세 공시를 수집한다.
- `yellowtown-recruitment-sync`: 처음학교로 추가모집 목록을 수집한다. 매일 05시대에 실행한다.
- `yellowtown-kindergarten-slack`: 일일 배치 결과를 Slack 리포트로 보낸다. 상세 결과 화면은 `supabase/batch-report/index.html`이다.
- `yellowtown-review-slack`: 새 후기를 Slack으로 알린다.

스키마 변경 이력은 `supabase/migrations/`에 Supabase CLI 형식(`<버전>_<이름>.sql`)으로 있다. 파일 버전은 운영 DB의 마이그레이션 기록(`supabase_migrations.schema_migrations`)과 같다. 첫 파일 `20261130225001_shared_reviews.sql`이 후기 기본 스키마다. 새 마이그레이션은 `supabase migration new <이름>`으로 만들고, `supabase db push`로 적용하기 전에 `supabase migration list --remote`로 기록이 맞는지 확인한다.

## 실행과 빌드

이 프로젝트는 **Flutter 3.44 / Dart ^3.10.4**가 필요하다. 이 머신의 PATH에 잡힌 `flutter`는 3.32라서 의존성 해석이 실패한다. fvm으로 설치한 SDK를 사용한다.

```sh
F=~/fvm/versions/3.44.0/bin/flutter
$F pub get
$F devices
$F run -d <기기-ID>                          # dev 프로젝트에 연결
$F run -d <기기-ID> --dart-define=APP_ENV=prod  # 운영 프로젝트에 연결
```

- **기본 연결 대상은 dev다.** dev 빌드는 화면 왼쪽 위에 "DEV" 띠가 보인다.
- Android Studio 실행 목록에는 `dev`, `prod` 구성이 있다(`.run/`).
- **스토어에 올리는 빌드는 반드시 `--dart-define=APP_ENV=prod`로 만든다.**
  - `$F build ipa --dart-define=APP_ENV=prod`
  - `$F build appbundle --dart-define=APP_ENV=prod`
  - Xcode에서 Archive할 때는 마지막 `flutter build`/`run`의 설정이 남아 있다. 먼저 `$F build ios --dart-define=APP_ENV=prod`를 실행한다.
  - 업로드 전에 "DEV" 띠가 없는지 확인한다.
- `APP_ENV`가 `dev`나 `prod`가 아니면 앱이 시작할 때 오류를 낸다.

- iOS 최소 버전은 18.0이다.
- Android 릴리스 빌드는 `android/key.properties`의 업로드 키로 서명한다. 이 파일은 저장소에 없다. 파일이 없으면 디버그 키로 대체해 빌드한다.
- 스토어 이미지와 아이콘 시안은 `design/`에 있다.

## 스토어 배포

[배포 및 재개 방법](docs/release.md)을 참고한다. `./release.sh --check`로 연결을 확인하고 `./release.sh`로 Play 내부 테스트와 App Store Connect에 업로드한다.

## 검증

```sh
$F analyze   # 2026-12-11: info 3건(스타일), 오류·경고 없음
$F test      # 2026-12-11: 26개 모두 통과
```

- `test/widget_test.dart`는 가짜 Supabase 응답과 예시 지도로 주요 흐름을 검증한다. 다루는 흐름은 지도 재검색, 검색, 상세, 후기 잠금과 작성, 프로필, 찜, 계정 관리, 탈퇴다. "공지 조회 실패" 로그는 테스트 목(mock)의 응답 형식 때문에 출력되며 실패가 아니다.
- `integration_test/`(공공지도, 후기 흐름, 공유 후기)는 실기기나 시뮬레이터가 필요하다. 이번 갱신에서는 실행하지 않았다. 일부는 예전 화면 흐름을 기준으로 작성되어 현재 앱과 맞지 않을 수 있다.

## 코드 구조

| 파일 | 역할 |
|---|---|
| `main.dart` | 앱 진입점, 테마, 지도 홈(네이버 지도·예시 지도), 영역 조회 |
| `catalog.dart` | `Institution` 모델, 브랜드 색상, 예시 기관과 예시 후기 |
| `public_map.dart` | OSM 배경(예시 지도용)과 Supabase 행을 `Institution`으로 변환 |
| `institution_search.dart` | 검색 화면 |
| `institution_sheet.dart`, `institution_info.dart` | 상세 시트와 공시 탭 |
| `shared_reviews.dart`, `review_editor.dart`, `review_tile.dart`, `empty_reviews.dart` | 후기 |
| `login_screen.dart`, `account_screen.dart`, `blocked_users_screen.dart` | 인증과 계정 |
| `profile_*.dart`, `favorites.dart` | 프로필, 사진, 닉네임, 찜 |
| `admission_notice.dart` | 홈 공지 배너와 공지 상세 |
| `recruitment_dates.dart` | 추가모집 기간 계산 |
| 그 외 | 공용 UI(`app_sheet`, `confirmation_sheet`, `highlight_message`, `institution_badge`, `splash`, `town_loading_indicator`) |

## 사용하지 않는 코드와 오래된 정보

다음 항목은 남아 있지만 운영 앱의 동작이 아니다. 작업할 때 근거로 삼지 않는다.

- **예시 지도**(`example_map.dart`, `catalog.dart`의 `institutions`·`sampleReviews`, `DeviceReviewStore`): 안양6동 가상 기관 4곳과 기기 저장 후기로 구성된다. `publicMap`이 없을 때만 동작하므로 지금은 테스트에서만 쓴다.
- **어린이집**: `InstitutionType.daycare`와 유형 필터 칩은 예시 지도에만 있다. 실제 데이터는 유치원뿐이며 어린이집 연동은 하지 않았다(`openspec/specs/institution-data/spec.md`).
- **만안구 스냅샷**(`assets/anyang_institutions.json`, `tool/build_anyang_snapshot.py`): 초기 15개 기관 스냅샷이다. 운영 앱은 이 파일을 읽지 않고(`includeCatalog: false`) 테스트만 사용한다. `assets/anyang_osm.json`은 예시 지도와 좌표 변환에 쓴다.
- **`lib/theme_settings.dart`**: 다크 모드 설정 화면이다. 어디에서도 참조하지 않으며 앱은 라이트 테마로 고정되어 있다.
- **초기 기획**: Next.js API, PostGIS, 서버 측 동기화 서비스, 별점 없는 후기, 경험 유형 입력, 네이버 SDK 등록 TODO 등은 이전 README에 있던 기획이다. 현재 구현과 다르다. 디자인 시안 `design/*-mvp.png`도 초기 시안이다.

## 관련 저장소

- `yellowtown-privacy-site`: 개인정보처리방침(`dist/index.html`)과 고객지원(`dist/support.html`) 정적 페이지다. 개인정보처리방침은 아직 "게시 전 검토용 초안"이다.

## 남은 일

- 개인정보처리방침 확정과 게시
- 어린이집 데이터 연동 여부 결정
- 찜 목록 서버 동기화 여부 결정
- 통합 테스트를 현재 화면 흐름에 맞게 정리하고 실기기에서 검증
- 후기 신고를 서버에 저장하는 기능과 신고 처리 운영 도구(현재는 앱에 안내만 표시)
