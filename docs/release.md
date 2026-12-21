# 노란동네 배포

저장소 루트에서 실행한다. 이 Mac에는 인증과 빌드 도구가 설정되어 있다.

| 명령 | 동작 |
| --- | --- |
| `./release.sh --check` | 다음 버전과 Play 내부 테스트 접근, Slack 설정 여부 확인 |
| `./release.sh --build-only` | 테스트와 운영용 AAB 및 iOS 아카이브 생성. 업로드 및 Git 변경 없음 |
| `./release.sh` | 패치 버전과 빌드 번호를 1 올려 배포 |
| `./release.sh minor` | 마이너 버전을 올리고 패치를 0으로 초기화한 뒤 배포 |
| `./release.sh build` | 버전은 유지하고 빌드 번호만 1 올려 배포 |
| `./release.sh --resume` | 실패한 단계부터 재개. minor와 build는 최초 모드를 함께 지정 |

## 실제 배포

1. 변경 사항을 커밋한 main에서 실행한다. `git log origin/main..HEAD --oneline`으로 함께 푸시할 로컬 커밋을 확인한다.
2. Play API 연결과 사용 중인 빌드 번호를 확인한다. Play 편집 세션은 사용자별로 생성되므로 배포 중 같은 서비스 계정으로 별도 편집을 시작하지 않는다.
3. 의존성 잠금 확인, Flutter 정적 분석, 전체 테스트를 수행한다. 정보 수준의 분석 메시지는 허용한다.
4. Android와 iOS 모두 APP_ENV=prod로 빌드한다. AAB 서명과 버전, 아카이브 앱 ID와 팀, 버전을 검증한다. 미리보기 산출물은 `build/releases/preview-버전+번호/`에 두고 실제 배포는 별도 폴더에 다시 빌드한다. Flutter가 생성한 Xcode 설정에도 마지막 빌드 환경이 남는다.
5. Google Play 내부 테스트 트랙에 배포한다. 기존 심사를 취소하지 않도록 ERROR_IF_IN_REVIEW를 사용한다. 내부 테스트 참여자는 이 버전을 받을 수 있다. 프로덕션 트랙과 테스터 목록은 변경하지 않는다.
6. Xcode로 App Store Connect에 업로드한다. Apple 처리 완료, 외부 TestFlight 그룹 배포, 앱 심사 제출과 스토어 출시는 별도 절차다.
7. 두 업로드 성공 후 pubspec.yaml 버전만 커밋하고 origin/main에 푸시한다. Slack에는 버전, 성공 여부, 성공한 커밋 또는 중단 단계만 보낸다. 웹훅이 없으면 터미널에만 출력한다.

## 실패 시

- 빌드 단계에서 중단되면 원인을 수정하고 처음 명령을 다시 실행한다.
- 업로드가 시작된 뒤에는 `git rev-parse --git-path yellowtown-release.json`이 가리키는 파일과 빌드 폴더를 유지한다. 같은 커밋에서 `./release.sh --resume`을 사용한다. Apple 응답이 끊겼다면 먼저 App Store Connect에서 해당 빌드가 접수됐는지 확인한다. 이미 접수된 동일 빌드는 다시 업로드할 수 없다.
- Play 등록 후 Apple 업로드가 실패해도 내부 테스트 등록은 유지된다. Git 푸시가 거절되면 강제 푸시를 하지 않는다. 원격이 앞서 있다면 원격 변경과 로컬 배포 커밋을 비교한 후 수동으로 통합한다.
- Slack 알림 실패만으로 빌드를 다시 배포하지 않는다.

## 다른 Mac에서 설정

Flutter 3.44.0 경로를 YT_FLUTTER로 지정할 수 있다. Android Studio JBR 또는 JAVA_HOME, Xcode 배포 계정, Git 원격 권한이 필요하다. Python 3.13과 uv를 사용한다.

```sh
uv venv --python 3.13 ~/keys/yt-release-py313
uv pip install --python ~/keys/yt-release-py313/bin/python -r tool/release-requirements.txt
~/keys/yt-release-py313/bin/python -B tool/test_release.py
```

인증 파일은 저장소 밖의 `~/keys`에 두고 파일 권한을 600으로 제한한다.

- `yellowtown-key.properties`와 해당 Android 업로드 키스토어. 업로드 인증서를 교체하면 스크립트의 SIGNER도 확인한다.
- `yellowtown-play.json`은 노란동네 앱 조회 및 테스트 트랙 출시 권한을 가진 서비스 계정의 인증 파일이다. 현재 등록한 공개 인증서의 만료일은 **2027년 12월 21일**이다. 만료 전에 교체하고 --check로 검증한다.
- `yellowtown-release-slack.url`은 배포 알림을 받을 Slack Incoming Webhook URL 한 줄이다.

[Google Play API 설정](https://developers.google.com/android-publisher/getting_started) · [Play 편집 확정](https://developers.google.com/android-publisher/api-ref/rest/v3/edits/commit) · [Apple 빌드 업로드](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
