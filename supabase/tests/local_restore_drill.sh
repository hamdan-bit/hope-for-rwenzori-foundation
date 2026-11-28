#!/usr/bin/env bash
# Backup/restore drill on the fresh CI-only Supabase stack. Never uses a hosted DB.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ "${CI:-}" == "true" ]] || { echo "Disposable CI only"; exit 2; }
[[ ! -e supabase/.temp/project-ref ]] || { echo "Linked project detected"; exit 2; }
container=supabase_db_hfrf-mis
docker inspect -f '{{.State.Running}}' "$container" | grep -qx true
restore_db="hfrf_restore_$$"
tmp="$(mktemp -d)"
created=0
marker=0
db() { docker exec -i "$container" psql -X -U postgres -d "$1" -v ON_ERROR_STOP=1 -At; }
cleanup() {
  if [[ "$created" == 1 ]]; then
    docker exec "$container" dropdb -U postgres --if-exists "$restore_db" || true
  fi
  if [[ "$marker" == 1 ]]; then
    printf "%s\n" "delete from config.lookup_values where namespace='f011_restore_probe' and code='synthetic';" | db postgres || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT
printf "%s\n" "insert into config.lookup_values(namespace,code,label) values ('f011_restore_probe','synthetic','Synthetic restore marker');" | db postgres
marker=1
docker exec "$container" pg_dump -U postgres -d postgres -Fc > "$tmp/backup.dump"
test -s "$tmp/backup.dump"
docker exec "$container" createdb -U postgres -T template0 "$restore_db"
created=1
docker exec -i "$container" pg_restore -U supabase_admin -d "$restore_db" --exit-on-error < "$tmp/backup.dump"
signature() {
  db "$1" <<'SQL'
select count(*) || ':' || count(*) filter(where c.relrowsecurity)
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where c.relkind in ('r','p') and n.nspname in
('iam','config','audit','media','cms','fundraising','finance','operations',
 'beneficiary','people','partnerships','analytics','communications','api');
select count(*) from supabase_migrations.schema_migrations;
select label from config.lookup_values where namespace='f011_restore_probe' and code='synthetic';
select count(*) from fundraising.donations;
SQL
}
expected="$(signature postgres)"
actual="$(signature "$restore_db")"
[[ "$actual" == "$expected" ]] || { echo "Restored signature mismatch"; exit 1; }
[[ "$actual" == $'109:109\n42\nSynthetic restore marker\n0' ]] || { echo "Unexpected restore baseline"; exit 1; }
echo "HFRF_RESTORE PASS local logical backup and restore, schema/RLS counts, migration ledger, synthetic marker and empty donation baseline"
