"""Read-only public gateway lab benchmark, local disposable CI only.
No user data, provider calls, external URLs, credentials or live traffic.
"""
import concurrent.futures
import json
import math
import os
import pathlib
import statistics
import time
import urllib.request

assert os.environ.get("CI") == "true", "Disposable CI only"
ROOT = pathlib.Path(__file__).resolve().parents[2]
assert not (ROOT / "supabase/.temp/project-ref").exists(), "Linked project prohibited"
BASE = "http://127.0.0.1:54321/functions/v1/hfrf-service"
PATHS = ("/health", "/public?resource=site_settings", "/public?resource=campaigns",
         "/public?resource=projects", "/public?resource=impact")
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
def read(path):
    start = time.perf_counter()
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    with opener.open(BASE + path, timeout=5) as res:
        assert res.status == 200
        assert "no-store" in res.headers.get("Cache-Control", "")
        payload = res.read(1024 * 1024 + 1)
        assert len(payload) <= 1024 * 1024, "Public response budget exceeded"
        assert json.loads(payload)["version"] == 1
    return (time.perf_counter() - start) * 1000

for path in PATHS:
    read(path)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    values = sorted(pool.map(read, PATHS * 10))
def pct(p):
    return round(values[math.ceil(len(values) * p) - 1], 1)
summary = {"requests": len(values), "concurrency": 4, "p50_ms": pct(.50),
           "p95_ms": pct(.95), "p99_ms": pct(.99), "max_ms": round(max(values), 1)}
print("HFRF_PERFORMANCE " + json.dumps(summary), flush=True)
assert summary["p95_ms"] <= 1000, "Local public read p95 exceeded proposed 1 second budget"
assert summary["max_ms"] <= 5000

# UAT08: a bounded mixed-route read workload, not a production capacity test.
# No writes, external traffic, real data or provider calls.
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
    samples = list(pool.map(read, PATHS * 40))
samples.sort()
def workload_pct(p):
    return round(samples[math.ceil(len(samples)*p)-1],1)
workload = {"requests":len(samples),"concurrency":8,"p50_ms":workload_pct(.5),
            "p95_ms":workload_pct(.95),"p99_ms":workload_pct(.99),"max_ms":workload_pct(1)}
print("HFRF_UAT08_PUBLIC_PERFORMANCE " + json.dumps(workload),flush=True)
assert workload["requests"] == 200
assert workload["p95_ms"] <= 1000 and workload["max_ms"] <= 5000, "Local mixed-read latency budget exceeded"
