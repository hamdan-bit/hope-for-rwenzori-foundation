#!/usr/bin/env python3
"""Prove real concurrent transaction locking on a disposable local database.
No hosted DB URL, real records, provider calls, or persistent fixtures.
"""
import os
import subprocess
import time

if os.environ.get("CI") != "true":
    raise SystemExit("Run this probe only in disposable CI")
env = dict(os.environ)
for key in ("PGURL", "DATABASE_URL", "PGSERVICE", "PGSERVICEFILE", "PGOPTIONS"):
    env.pop(key, None)
env.update(PGHOST="127.0.0.1", PGPORT="54322", PGUSER="postgres",
           PGDATABASE="postgres", PGPASSWORD="postgres", PGCONNECT_TIMEOUT="5")
cmd = ["psql", "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-v", "VERBOSITY=verbose"]

def query(sql):
    return subprocess.run(cmd, input=sql, text=True, capture_output=True,
                          env=env, timeout=15, check=True).stdout.strip()

for name, sql, competing, key in [
    ("finance", "update finance.budgets set name=name where false;",
     "update finance.budget_lines set amount_minor=amount_minor where false;", 9),
    ("operations", "update operations.projects set name=name where false;",
     "update people.departments set name=name where false;", 12),
]:
    holder = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True, env=env)
    try:
        holder.stdin.write("begin;\n" + sql + "\n")
        holder.stdin.flush()
        # Check actual advisory lock from an independent connection, not timing alone.
        deadline = time.monotonic() + 10
        while True:
            locked = query(f"select exists(select 1 from pg_locks where locktype='advisory' "
                           f"and classid=902117 and objid={key} and objsubid=2 and granted);")
            if locked == "t":
                break
            if time.monotonic() > deadline:
                raise AssertionError(f"{name}: expected lock not acquired")
            time.sleep(0.1)
        contender = subprocess.run(cmd, text=True, input="begin; set local lock_timeout='750ms';\n"
                                   + competing + "\nrollback;\n", capture_output=True,
                                   timeout=10, env=env)
        assert contender.returncode != 0 and "55P03" in contender.stderr, (name, contender.stderr)
        holder.stdin.write("rollback;\n\\q\n")
        holder.stdin.flush()
        assert holder.wait(timeout=10) == 0, holder.stderr.read()
        query("begin; set local lock_timeout='2s';\n" + competing + "\nrollback;")
        print(f"PASS {name}: competing transaction blocked; released on rollback; retry succeeded")
    finally:
        if holder.poll() is None:
            holder.kill()
            holder.wait(timeout=5)
print("HFRF_CONCURRENCY 2/2 passed (statement-level finance/operations advisory locks)")
