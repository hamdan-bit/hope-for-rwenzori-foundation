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
archive="/tmp/hfrf-restore-archive-$"
list="/tmp/hfrf-restore-list-$"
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
  docker exec "$container" rm -f "$archive" "$list" || true
  rm -rf "$tmp"
}
trap cleanup EXIT
printf "%s\n" "insert into config.lookup_values(namespace,code,label) values ('f011_restore_probe','synthetic','Synthetic restore marker');" | db postgres
marker=1
docker exec "$container" pg_dump -U postgres -d postgres -Fc --exclude-schema=cron > "$tmp/backup.dump"
test -s "$tmp/backup.dump"
docker exec "$container" createdb -U postgres -T template0 "$restore_db"
created=1
# pg_cron is primary-database-only. Exclude its extension metadata from
# this alternate-database application recovery drill; retain all application ACLs.
docker exec -i "$container" pg_restore --list < "$tmp/backup.dump" > "$tmp/full.list"
# Filter exact scheduler namespace metadata as well as the extension itself.
# pg_dump can retain ACL entries for extension-owned objects even with -N cron.
awk '
  /^[0-9]+;/ && (
    / EXTENSION - pg_cron([[:space:]]|$)/ ||
    / COMMENT - EXTENSION pg_cron([[:space:]]|$)/ ||
    / (ACL|COMMENT|SECURITY LABEL|DEFAULT ACL) cron[[:space:]]/ ||
    / (ACL|COMMENT|SECURITY LABEL) - (SCHEMA )?cron([[:space:]]|$)/ ||
    / SCHEMA - cron([[:space:]]|$)/
  ) { print ";" $0; next }
  { print }
' "$tmp/full.list" > "$tmp/restore.list"
# Check remaining ACLs do not target the omitted scheduler namespace.
if grep -E '^[0-9]+;.* (ACL|COMMENT|SECURITY LABEL|DEFAULT ACL) cron[[:space:]]' "$tmp/restore.list"; then
  echo "Unexpected scheduler metadata retained"; exit 1
fi
grep -q '^;.* EXTENSION - pg_cron' "$tmp/restore.list"
echo "Application recovery scope: cron schema and extension excluded"
docker cp "$tmp/backup.dump" "$container:$archive"
docker cp "$tmp/restore.list" "$container:$list"
docker exec "$container" pg_restore -U supabase_admin -d "$restore_db" --exit-on-error --use-list="$list" "$archive"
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
select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
where c.relkind in ('r','p') and n.nspname in
('iam','config','audit','media','cms','fundraising','finance','operations',
 'beneficiary','people','partnerships','analytics','communications','api')
and (has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
or has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
or has_table_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'));
SQL
}
expected="$(signature postgres)"
actual="$(signature "$restore_db")"
[[ "$actual" == "$expected" ]] || { echo "Restored signature mismatch"; exit 1; }
[[ "$actual" == $'109:109\n42\nSynthetic restore marker\n0\n0' ]] || { echo "Unexpected restore baseline"; exit 1; }
echo "HFRF_RESTORE PASS local application logical restore (scheduler excluded), schema/RLS/grant checks, migration ledger, synthetic marker and empty donation baseline"
