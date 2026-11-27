#!/usr/bin/env bash
# Run cumulative regression ONLY against the isolated, empty local Supabase stack.
# Uses default local Supabase DB port; never takes a remote DB URL.
set -euo pipefail
cd "$(dirname "$0")/../.."
command -v supabase >/dev/null
command -v psql >/dev/null
echo "This script resets the local Supabase database and destroys local data."
if [[ "${1:-}" != "--reset-local" ]]; then
  echo "Pass --reset-local explicitly after confirming this is a disposable local stack."
  exit 2
fi
supabase start
supabase db reset --local
supabase test db
export PGHOST=127.0.0.1 PGPORT=54322 PGUSER=postgres PGDATABASE=postgres PGPASSWORD=postgres
unset PGURL DATABASE_URL PGSERVICE PGSERVICEFILE PGOPTIONS
for f in supabase/tests/manual/*_verify.sql; do
  echo "Running $f"
  psql -X -v ON_ERROR_STOP=1 -f "$f"
done
echo "All cumulative local regression scripts completed."
