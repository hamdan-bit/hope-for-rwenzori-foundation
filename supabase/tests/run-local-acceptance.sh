#!/usr/bin/env bash
# Isolated, disposable local stack only. No remote DB URL.
set -euo pipefail
cd "$(dirname "$0")/../.."
command -v supabase >/dev/null
command -v psql >/dev/null
if [[ "${1:-}" != "--reset-local" ]]; then
  echo "Pass --reset-local explicitly after confirming the local stack is disposable."
  exit 2
fi
if [[ -e supabase/.temp/project-ref ]]; then
  echo "Refusing reset: linked Supabase project detected."
  exit 2
fi
supabase start
supabase db reset --local
supabase test db supabase/tests/database
export PGHOST=127.0.0.1 PGPORT=54322 PGUSER=postgres PGDATABASE=postgres PGPASSWORD=postgres
unset PGURL DATABASE_URL PGSERVICE PGSERVICEFILE PGOPTIONS
passed=0
skipped=0
for f in supabase/tests/manual/*_verify.sql; do
  if [[ "$(basename "$f")" == "004a_rls_event_trigger_verify.sql" ]] &&
     [[ "$(psql -X -At -v ON_ERROR_STOP=1 -c "select to_regprocedure('public.rls_auto_enable()') is null")" == "t" ]]; then
    # M004a explicitly supports local stacks without the hosted automatic RLS hook.
    # Keep the original strict hosted test intact.
    echo "SKIP (local platform hook absent): $f"
    skipped=$((skipped+1))
    continue
  fi
  echo "Running $f"
  psql -X -v ON_ERROR_STOP=1 -f "$f"
  passed=$((passed+1))
done
# Explicitly check the application's own RLS and grants independent of platform hook.
psql -X -v ON_ERROR_STOP=1 <<'SQL'
do $check$
declare n integer;
begin
  select count(*) into n from pg_class c join pg_namespace s on s.oid=c.relnamespace
  where c.relkind in ('r','p') and s.nspname in
    ('iam','config','audit','media','cms','fundraising','finance','operations',
     'beneficiary','people','partnerships','analytics','communications','api');
  if n <> 114 then raise exception 'Expected 114 application tables, got %',n; end if;
  if exists (
    select 1 from pg_class c join pg_namespace s on s.oid=c.relnamespace
    where c.relkind in ('r','p') and s.nspname in
      ('iam','config','audit','media','cms','fundraising','finance','operations',
       'beneficiary','people','partnerships','analytics','communications','api')
      and (not c.relrowsecurity or
        has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or
        has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or
        has_table_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
  ) then raise exception 'Application RLS or direct grants invalid'; end if;
end
$check$;
SQL
echo "HFRF_MANUAL_REGRESSION passed=$passed skipped=$skipped"
