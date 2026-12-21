#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
export PYTHONDONTWRITEBYTECODE=1
python="$HOME/keys/yt-release-py313/bin/python"
if [[ ! -x "$python" ]]; then
  echo '배포 환경 설정은 docs/release.md를 확인하세요.' >&2
  exit 1
fi
exec "$python" tool/release.py "$@"
