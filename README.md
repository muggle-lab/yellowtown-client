# 노란동네 개발 인수인계

2026-11-29 기준. iOS·Android용 Flutter 앱을 개발하기 위한 기획 및 조사 기록이다.

## 앱 실행

Flutter 3.38.5(Dart 3.10.4)에서 확인했다. 프로젝트 루트에서 다음 명령을 실행한다. iOS는 Xcode에서 시뮬레이터를 열고, Android는 설치된 에뮬레이터를 먼저 시작한다.

```sh
flutter pub get
flutter devices
flutter run -d <기기-ID>
```

- 기본 지도에서 안양시 만안구 유치원을 탐색한다. 이름이나 주소를 검색하거나 지도 마커를 눌러 같은 기관 상세를 연다. 운영 시간과 출처를 확인하고 학부모 후기 탭에서 후기를 작성할 수 있다.
- 실제 기관의 후기는 Supabase 계정과 유치원코드로 저장한다. 예시 지도는 기기 저장소를 사용한다.

### 유치원 데이터 갱신

유치원알리미 일반현황 API의 2026년 2차 자료를 앱에 포함했다. 2026-12-01 조회 결과 만안구 15곳 모두 기관코드와 좌표가 있었다. 좌표가 누락된 기관도 검색과 상세에서 조회할 수 있다. 앱은 저장된 스냅샷을 읽으며 수집할 때만 인증키를 사용한다.

프로젝트의 로컬 파일 `.env.local` 또는 환경변수 `KINDER_API_KEY`에 발급된 키를 설정하고 아래 명령을 실행한다.

```sh
python3 tool/build_anyang_snapshot.py --timing 20262
```

같은 차수의 경기도 공개 JSON에서 주소가 만안구인 17곳과 API 결과를 기관명·주소로 대조했다. 15곳이 일치했고 공개 파일에만 만안초등학교병설유치원과 삼성초등학교병설유치원이 있었다. 두 기관이 API 응답에서 빠진 사유는 확인되지 않았다. [공시자료 다운로드](https://e-childschoolinfo.moe.go.kr/openData.do) · [일반현황 API](https://e-childschoolinfo.moe.go.kr/openApi/history/basicInfo2.do)

배경 지도는 OpenStreetMap 기여자의 ODbL 자료를 사용한다. 범위는 126.893–126.948°E, 37.371–37.435°N이다. 해당 범위의 OSM XML을 준비하고 수집 명령에 `--osm 파일경로`를 추가하면 배경도 갱신한다. [OpenStreetMap 저작권](https://www.openstreetmap.org/copyright)

### 후속 연동

- 네이버 모바일 지도 SDK를 서비스에 적용하려면 네이버 클라우드 애플리케이션에 Android `com.mugglelab.yellowtown`, iOS `com.mugglelab.yellowtown`을 등록하고 Client ID를 발급받는다. [네이버 클라우드 Maps 애플리케이션 등록](https://guide.ncloud-docs.com/docs/en/maps-app)
- 실제 기관은 서울 리전의 Supabase 프로젝트 yellowtown을 기본 사용한다. [후기 서버 안내](server/README.md)

### 검증 명령

```sh
flutter analyze
flutter test
flutter test integration_test -d <기기-ID>
```

통합 테스트는 선택한 기기의 앱 데이터에 테스트 후기를 작성한다. iOS에서 실제 프로세스 종료와 재실행을 검증하려면, 테스트용 시뮬레이터에서 쓰기와 읽기를 각각 실행한다. `fixture`는 실행마다 새로운 값으로 설정한다.

```sh
device='<iOS 시뮬레이터 ID>'
fixture="시뮬레이터 재실행 확인 $(date +%s)"
flutter drive -d "$device" --keep-app-running \
  --driver=test_driver/review_flow_driver.dart \
  --target=integration_test/review_flow_test.dart \
  --dart-define="REVIEW_RELAUNCH_FIXTURE=$fixture"
xcrun simctl terminate "$device" com.mugglelab.yellowtown
flutter drive -d "$device" --keep-app-running \
  --driver=test_driver/review_flow_driver.dart \
  --target=integration_test/review_flow_test.dart \
  --dart-define="REVIEW_RELAUNCH_FIXTURE=$fixture" \
  --dart-define=REVIEW_RELAUNCH_READ=true
```

두 `flutter drive` 명령에 `--dart-define=CAPTURE_SCREENS=true`를 추가하면 화면이 `build/verification/`에 저장된다. 캡처 이름에 맞춰 쓰기 단계는 라이트, 읽기 단계는 다크 모드로 설정한다.

### 공공데이터 미리보기 검증

- `flutter analyze`에서 문제가 발견되지 않았고 위젯 테스트 3개가 통과했다.
- iPhone 17 Pro(iOS 26.2)에서 공공지도 실행, 어린이집 유형 필터, 기준 주소 검색, 운영 상태 조회, 상세를 닫은 뒤 필터 유지, 예시 지도 전환을 확인했다.
- Android API 35 가상 기기(`YellowTown_API_35`)에서는 공공지도 검색과 예시 후기 등록·네이티브 저장소 재조회 통합 테스트 2개가 통과했다. 테스트를 재실행하려면 가상 기기를 먼저 시작하고 `flutter test integration_test -d <기기-ID>`를 실행한다.
- 실기기와 실제 위치 권한, 지도 SDK, 다중 사용자 후기 검증은 남아 있다.

### 기존 예시 버전에서 확인한 범위

- 정적 분석에서 문제가 발견되지 않았다. 위젯 테스트 2개가 지역 검색과 유형 필터, 상세를 닫은 뒤 지도 상태 유지, 공백 입력 방지, 저장 실패 후 재시도와 본문 보존, 기관별 후기 분리를 확인했다.
- iPhone 17 Pro(iOS 26.2) 시뮬레이터에서 후기 등록 후 같은 기관의 후기 탭에 새 글이 표시되고, 앱 프로세스를 종료한 뒤 다시 실행해도 같은 글을 읽는 것을 확인했다. 지도와 후기 탭의 라이트·다크 화면 및 라이트 후기 작성 화면을 확인했다.
- 예시 버전의 iOS 검증 후 Android 에뮬레이터 검증을 위 공공데이터 미리보기 단계에서 진행했다.

## 제품과 이름

부모가 현 위치 주변의 유치원·어린이집을 지도에서 찾고, 기관 정보와 다른 보호자의 경험을 읽고 직접 후기를 남기는 서비스다. 호갱노노의 지도 중심 탐색과 당근의 동네 지도·상세 시트 구성을 참고했다.

현재 시안명은 **노란동네**다. 어두운 지도 위의 노란 마커와 동네 부모의 경험을 연결한 이름이다. 영문 제안은 **Noran Town**, 직역 후보는 **Yellow Town**이며 작업 폴더명은 YellowTown이다. 다른 후보는 도란동네, 자람지도, 어디다닐까, 첫동네, 동네새싹, 노란핀이다. 영문명 확정과 상표·스토어 중복 확인은 남아 있다.

## 출시 화면

1. **지도 홈** — 현 위치를 중심으로 지도를 열고 유치원·어린이집 마커를 표시한다. 검색창과 전체·유치원·어린이집 필터를 지도 위에 띄운다. 유치원은 노란 건물, 어린이집은 크림색 새싹으로 구분한다. 권한 거절 시 동네·기관명으로 탐색할 수 있게 한다.
2. **기관 상세** — 마커를 누르면 지도 위에 상세 시트가 열린다. 기관 정보와 학부모 후기 탭을 제공한다. 이름·주소·설립유형·운영정보 등은 원천이 제공하는 범위에서 표시한다. 시트를 닫으면 탐색하던 지도 위치로 돌아간다.
3. **후기 작성** — 선택한 기관명을 표시하고 본문만 입력받는다. 등록 후 같은 기관의 후기 목록으로 돌아간다. 경험 유형·경험 시기·별점은 출시 입력 항목에서 제외한다.

[최신 다크모드 시안](design/dark-mvp.png) · [입력을 간소화한 라이트 시안](design/light-mvp.png)

참고 화면은 [지도](design/reference-map.jpg)와 [기관 상세](design/reference-detail.PNG)다. 시안의 기관·좌표·후기는 예시이며, 참고 화면의 채팅·포인트·별점은 출시 요구사항에 포함하지 않았다.

## 데이터 조사

- **기관 목록** — [유치원알리미 Open API](https://e-childschoolinfo.moe.go.kr/openApi/openApiList.do)와 [어린이집정보공개포털 API](https://info.childcare.go.kr/info/oais/openapi/OpenApiSlL.jsp)를 각각 사용한다는 제안이다. [서울시 어린이집 표준 데이터](https://data.seoul.go.kr/dataList/OA-20300/S/1/datasetView.do)는 기관코드, 운영상태, 좌표, 정원, 통학차량 등 제공 항목을 확인할 수 있는 지역 사례다. 지역·원천별 좌표 누락률과 실제 API 응답은 아직 검증하지 않았다.
- **외부 후기** — [네이버 지역 검색 API](https://developers.naver.com/docs/serviceapi/search/local/local.md)는 기관 검색 결과를 제공하며 개별 리뷰 본문은 응답에 없다. 카카오는 [장소 검색](https://developers.kakao.com/docs/ko/kakaomap/rest-api)의 상세 URL로 연결하는 방식을 안내한다. [카카오 리뷰 연동 안내](https://devtalk.kakao.com/t/api/135022). 첫 출시는 자체 후기를 대상으로 한다. 외부 원문 재게시 권한이나 제휴는 확인되지 않았다.
- **기관 식별** — 서비스 내부 기관 ID에 후기를 연결한다. 원천별 식별자의 안정성을 확인한 후 출처와 식별자 조합으로 동기화한다. 이름이 같은 기관, 이름이 바뀐 기관, 휴·폐원 기관 처리 기준을 실제 데이터로 점검한다.

## 기술 선택

**클라이언트는 Flutter로 결정했다.** 네이티브 개별 개발과 KMP도 비교했으며, 동일한 두 플랫폼 화면과 후기 흐름을 함께 관리하는 점을 우선했다. 아래 구성은 구현 전 제안이다.

| 영역 | 제안과 근거 |
|---|---|
| 지도 | 네이버 지도 SDK와 커뮤니티 플러그인 flutter_naver_map. 기본 야간 옵션은 내비게이션 지도 유형에 제약이 있어 커스텀 스타일로 다크 지도를 검증한다. |
| API·운영 | Next.js와 TypeScript. 지도 경계·기관 유형 조회, 상세, 후기 등록·수정·삭제, 신고 처리를 담당한다. |
| 저장 | 관리형 PostgreSQL과 PostGIS. 카메라 이동 종료 시 보이는 범위의 기관만 공간 인덱스로 조회한다. 사용자 이동 이력 저장은 필요하지 않다. |
| 인증 | Supabase Auth. 기관 정보는 비로그인 상태에서도 열람할 수 있다. 후기 작성과 다른 사용자의 후기 열람은 로그인 후 서버에서 권한을 확인하는 구성이다. |
| 동기화 | TypeScript 예약 작업. 공공데이터 기준일과 운영 상태를 보존하고 기관 목록을 주기적으로 갱신한다. |

[Flutter 지도 플러그인](https://pub.dev/packages/flutter_naver_map) · [스타일 옵션](https://pub.dev/documentation/flutter_naver_map/latest/flutter_naver_map/NaverMapViewOptions-class.html) · [Flutter 네이티브 뷰 성능 고려사항](https://docs.flutter.dev/platform-integration/android/platform-views) · [KMP 공유 범위](https://kotlinlang.org/docs/multiplatform/faq.html)

## 첫 구현에서 확인할 것

1. 한 지역의 두 원천 데이터를 실제로 조회해 식별자·좌표·운영상태·갱신주기와 이용조건을 확인한다.
2. iPhone과 중급 Android 실기기에서 다크 지도, 마커 겹침, 지도와 시트의 제스처, 시트를 닫은 뒤 카메라 위치 복원을 확인한다.
3. 같은 기관에서 후기 작성 → 등록 → 앱 재실행 → 다시 읽기까지 연결한다. 이후 인증 방식과 운영 도구 범위를 확정한다.

## 개발 착수 순서

첫 작업 단위는 예시 기관으로 지도 탐색부터 후기 등록까지 이어지는 Flutter 화면 흐름이다. 안양6동 안양천서로 177 일대를 개발용 예시 지역으로 사용한다. 실제 서비스 지역은 공공데이터 검증 후 결정한다.

| 순서 | 구현 작업 | 완료 기준 |
|---|---|---|
| 1. 지도 홈 | 두 시안에 공통인 검색창·유형 필터·기관명 마커·현 위치 버튼을 배치한다. 유치원은 건물, 어린이집은 새싹 아이콘을 쓴다. | 유형을 바꾸면 해당 마커만 보인다. 위치 권한을 거절해도 동네나 기관명을 검색해 상세를 열 수 있다. |
| 2. 기관 상세 | 선택한 기관의 내부 ID로 상세 시트를 연다. 상단에 기관명과 주소를 두고 기관 정보·학부모 후기 탭을 구성한다. | 같은 이름을 가진 두 기관의 후기가 구분된다. 후기가 없는 기관에서도 작성할 수 있고, 시트를 닫으면 직전 지도 중심·확대 수준·필터가 유지된다. |
| 3. 후기 작성 | 기관명, 본문 입력란, 실명 제외 안내, 하단 등록 버튼을 배치한다. 작성 중 키보드가 열려도 등록 버튼에 접근할 수 있게 한다. | 공백 본문은 등록할 수 없다. 등록 성공 시 같은 기관의 후기 탭에 새 글이 한 번만 표시된다. 등록 실패 시 본문을 유지해 다시 시도할 수 있다. |
| 4. 실제 연동 | 예시 데이터 공급부를 실제 기관 조회·후기 저장으로 교체한다. 지도 SDK와 인증은 위 기술 제안의 검증 결과를 반영한다. | 비로그인 기관 정보 열람과 로그인 후 후기 작성을 확인한다. 앱을 재실행해 같은 기관을 다시 열었을 때 등록한 후기가 남아 있다. |

### 고도화 작업 목록

- [ ] **서비스용 후기 등록 및 열람 정책** — 사용자가 직접 후기를 1건 이상 등록하면 다른 사용자의 후기 본문을 열람할 수 있다. 첫 후기를 등록하기 전에는 후기 본문을 잠그고, 후기 탭에 열람 조건과 **후기 작성하기** 버튼을 표시한다. 등록에 성공하면 잠금이 즉시 풀리며, 등록에 실패하면 잠금 상태를 유지한다. 예시 지도에는 기기 저장 기록 기준으로 적용했다. 서비스 연동 시 서버에서 계정별 등록 이력을 확인한다.

### 구현 전에 나눠 확인할 항목

- **데이터** — 한 지역에서 유치원과 어린이집 응답을 각각 확보한다. 원천 ID, 좌표, 운영상태, 기준일을 내부 필드에 대응시키고 누락 사례를 기록한다. 좌표가 없는 기관에는 임의의 마커를 만들지 않는다.
- **지도** — iOS·Android 시험용 앱에서 다크 스타일과 두 종류의 마커를 먼저 띄운다. 실기기에서 지도 이동과 시트 드래그가 충돌하는지 확인한 뒤 지도 플러그인을 확정한다.
- **화면 검수** — 다크·라이트 모두에서 선택한 필터, 활성 탭의 밑줄, 노란색 작성·등록 버튼을 시안과 대조한다. 검색 결과 없음, 후기 없음, 조회 실패, 등록 중 상태도 점검한다.
