#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
client_id=$(sed -n 's/^NAVER_MAP_CLIENT_ID=//p' .env.local)
if [ -z "$client_id" ]; then
  echo 'NAVER_MAP_CLIENT_ID 설정을 확인해 주세요.' >&2
  exit 1
fi
exec flutter run "--dart-define=NAVER_MAP_CLIENT_ID=$client_id" "$@"
