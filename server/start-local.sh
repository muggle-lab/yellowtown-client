#!/bin/sh
set -eu
cd "$(dirname "$0")"
umask 077
state="$PWD/.local"
mkdir -p "$state/socket"
export PGHOST="$state/socket" PGPORT=55439 PGUSER="$(id -un)"
export PGDATABASE=yellowtown
if [ ! -d "$state/postgres" ]; then
  initdb -D "$state/postgres" --auth-local=trust --encoding=UTF8 >/dev/null
fi
if ! pg_ctl -D "$state/postgres" status >/dev/null; then
  pg_ctl -D "$state/postgres" -l "$state/postgres.log" -o "-k '$PGHOST' -p $PGPORT -c listen_addresses=''" -w start
fi
if ! psql -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname='yellowtown'" | grep -qx 1; then createdb yellowtown; fi
if [ -z "$(psql -Atc "SELECT to_regclass('public.reviews')")" ]; then
  psql -v ON_ERROR_STOP=1 -f migrations/001_reviews.sql
fi
export DATABASE_URL=postgresql:///yellowtown FIREBASE_PROJECT_ID=demo-yellowtown FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
set -- ./node_modules/.bin/firebase emulators:exec --only auth --project "$FIREBASE_PROJECT_ID" --export-on-exit="$state/auth"
if [ -d "$state/auth" ]; then set -- "$@" --import="$state/auth"; fi
exec "$@" 'node api.mjs'
