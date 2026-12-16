# yellowtown-client

## Git: main 반영 규칙

main에는 머지 커밋을 만들지 않는다. 작업 커밋만 선형으로 반영한다.

1. 작업 브랜치에서 최신 main 위로 리베이스한다: `git rebase main` (원격 기준이면 `git fetch` 후 `git rebase origin/main`).
2. 충돌이 나면 해결하고 `git rebase --continue`로 이어간다.
3. main에서 fast-forward로만 반영한다: `git merge --ff-only <branch>`.
4. `--ff-only`가 실패하면 그사이 main이 바뀐 것이다. 1번부터 다시 한다.

- `git merge --no-ff`, 일반 `git merge`, main을 작업 브랜치로 merge하는 것은 쓰지 않는다.
- 저장소 설정에 `merge.ff=only`, `pull.rebase=true`가 걸려 있어 머지 커밋이 필요한 병합은 실패한다. 설정을 끄거나 우회하지 말고 리베이스한다.
- GitHub PR은 "Rebase and merge"로 반영한다.

## Supabase 접근

이 머신에서 CLI와 MCP로 접근할 수 있다. "접근할 수 없다"고 판단하기 전에 아래를 먼저 쓴다.

| 환경 | 프로젝트 | ref |
|---|---|---|
| prod | yellowtown | `zykviymtkudfsxogtfez` |
| dev | yellowtown-dev | `hlygonavhxobsprxridh` |

- CLI: `~/.local/bin/supabase`(로그인됨). 대상은 항상 `--remote=<ref>`로 명시한다. `link` 상태는 워크트리마다 달라서 맨 `--remote`에 기대지 않는다.
  - 조회: `supabase db query --remote=<ref> --read-only "<sql>"`
  - 마이그레이션 대조: `supabase migration list --remote=<ref>`
  - 쓰기 명령(`db push`, `migration repair`, 쓰기 SQL, `functions deploy`)은 `--yes`가 필요하다. dev는 바로 써도 된다. prod는 사용자 승인을 받은 뒤에만 붙인다.
  - dev DB 비밀번호는 키체인 `yellowtown-dev db`에 있다: `-p "$(security find-generic-password -s 'yellowtown-dev db' -a postgres -w)"`
- MCP: 사용자 범위 `supabase` 서버. **prod에 고정**되어 있으므로 dev 작업은 CLI로 한다. OAuth를 쓰지 않고 `headersHelper`(`~/.local/bin/supabase-mcp-headers`)가 CLI 로그인 토큰을 키체인에서 읽어 인증한다. 연결이 안 되면 `supabase projects list`로 CLI 로그인부터 확인한다. 쓰기 도구(`apply_migration`, `execute_sql`의 쓰기 등)는 CLI와 같이 사용자 승인 후에만 쓴다.
- 스키마 변경은 `supabase migration new <이름>`으로 `supabase/migrations/`에 만든다. 파일 버전은 운영 `supabase_migrations.schema_migrations` 기록과 일치한다.
- 앱의 연결 대상은 `lib/app_env.dart`가 정한다. 기본은 dev이고 `--dart-define=APP_ENV=prod`일 때만 prod다. 스토어용 빌드 명령에는 이 옵션을 반드시 넣는다.
- 스키마 변경 순서: dev에 `db push` → 앱을 dev로 확인 → main 반영 → 승인 후 prod에 `db push`.
- dev에서는 댓글·답글 푸시용 `community-push`만 활성화한다. Vault에 community_push_url과 community_push_secret이 있다. 다른 예약 작업은 기존대로 꺼 둔다.
- dev 데이터는 `supabase/seed.sql`(안양시 유치원·추가모집, `tool/build_dev_seed.py`로 생성)이다. 사용자 데이터는 prod에서 가져오지 않는다.
