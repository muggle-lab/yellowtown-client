---
name: yellowtown-release
description: 노란동네(YellowTown) Flutter 클라이언트의 배포 준비 확인, 운영용 빌드 검증, Google Play 내부 테스트와 App Store Connect 동시 업로드, 중단된 배포 재개에 사용한다. 일반 개발 빌드, 실기기 실행, 웹 배포에는 사용하지 않는다.
---

# 노란동네 배포

현재 위치가 YellowTown이면 yellowtown-client로 이동한다. 클라이언트 저장소 안이면 Git 루트로 이동한다. release.sh와 docs/release.md, 앱 ID com.mugglelab.yellowtown을 확인한다. 다른 앱에서는 실행하지 않는다.

사용자 요청과 호출 인자(Claude Code의 경우 $ARGUMENTS)를 해석해 아래 명령 중 하나를 고른다. 인자를 셸에 그대로 전달하지 않는다. 실행 방법을 묻는 질문에는 설명만 한다.

| 요청 | 명령 |
| --- | --- |
| 인자 없는 스킬 호출, check, 준비 확인 | `./release.sh --check` |
| preview, --build-only, 업로드 없이 빌드 검증 | `./release.sh --build-only` |
| 배포해줘, patch, 일반 버전 배포 | `./release.sh patch` |
| build, 버전 유지하고 빌드 번호만 올려 배포 | `./release.sh build` |
| minor, 마이너 버전 배포 | `./release.sh minor` |
| resume, 중단된 배포 재개 | 최초 모드와 함께 `./release.sh patch --resume`에서 patch를 해당 모드로 바꿔 실행 |

- 업로드 제외 조건이 있으면 항상 --build-only를 붙인다. 예를 들어 `./release.sh build --build-only`는 버전 유지 빌드를 검증한다. 버전 파일만 수정하는 요청, 한 플랫폼만 업로드하는 요청에는 양쪽 배포 명령을 사용하지 않는다.
- 실제 배포는 명시적 배포 요청 또는 위 배포 모드가 있을 때만 실행한다. 불명확한 인자나 충돌하는 지시는 먼저 확인한다.
- 배포 전 docs/release.md와 `git status -sb`, `git log origin/main..HEAD --oneline`, pubspec.yaml을 확인한다. 기본 패치는 패치 번호를, minor는 마이너 번호를 올리고 패치를 0으로 만든다. 세 모드 모두 빌드 번호를 1 올린다. 대상 버전과 함께 푸시될 로컬 커밋을 알린다. 사용자 변경을 임의로 커밋하거나 숨기지 않는다.
- 스크립트는 Play 내부 테스터에게 배포하고 App Store Connect에 업로드한 뒤 버전 커밋과 main 푸시, Slack 알림을 수행한다. 스크립트 밖에서 이 작업을 중복 수행하지 않는다. 프로덕션 출시와 심사 제출은 포함하지 않는다.
- 재개 시 `git rev-parse --git-path yellowtown-release.json`이 가리키는 상태 파일의 tag, stage, head와 현재 커밋을 확인한다. push 단계에서는 이미 커밋된 버전을 사용한다. 나머지 단계는 이전 버전과 tag를 비교해 모드를 정한다. 접수 여부가 불명확하면 해당 스토어에서 먼저 확인한다. 상태를 삭제하거나 새 번호로 임의 재시도하지 않는다.
- 인증 파일 내용과 웹훅은 출력하지 않는다. 완료 후 실제로 확인된 버전, 플랫폼별 결과, Git 및 Slack 상태를 요약한다. 미리보기와 실제 업로드를 구분하고 실패 시 완료된 단계와 남은 작업을 알린다.
