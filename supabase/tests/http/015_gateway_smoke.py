#!/usr/bin/env python3
"""Public HFRF development gateway acceptance checks. No credentials needed."""
import argparse
import json
import urllib.request
import urllib.error

def request(base, path, method="GET", payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(base.rstrip("/") + path, data=data, method=method,
                                 headers={"Content-Type":"application/json"} if data is not None else {})
    try:
        response = urllib.request.urlopen(req, timeout=25)
    except urllib.error.HTTPError as exc:
        response = exc
    with response:
        return response.status, response.headers, json.loads(response.read())

def main():
    p = argparse.ArgumentParser()
    p.add_argument("base", help="Edge Function base URL, including /functions/v1/hfrf-service")
    p.add_argument("--empty-dev", action="store_true", help="Assert no published development data")
    a = p.parse_args()
    cases = [
        ("/health","GET",None,200),
        ("/public?resource=site_settings","GET",None,200),
        ("/public?resource=pages","GET",None,200),
        ("/public?resource=articles","GET",None,200),
        ("/public?resource=stories","GET",None,200),
        ("/public?resource=campaigns","GET",None,200),
        ("/public?resource=slides","GET",None,200),
        ("/public?resource=impact","GET",None,200),
        ("/public?resource=reports","GET",None,200),
        ("/public?resource=partners","GET",None,200),
        ("/public?resource=unknown","GET",None,400),
        ("/public?resource=pages&limit=51","GET",None,400),
        ("/media/00000000-0000-0000-0000-000000000000","GET",None,404),
        ("/admin","POST",{"action":"my_notifications","args":{}},401),
        ("/contact","POST",{},503),
        ("/subscribe","POST",{},503),
    ]
    for path, method, payload, expected in cases:
        status, headers, body = request(a.base, path, method, payload)
        assert status == expected, f"{path}: expected {expected}, got {status}"
        assert "no-store" in headers.get("Cache-Control","").lower(), f"{path}: missing no-store"
        if expected == 200:
            assert body.get("version") == 1, f"{path}: incorrect API version"
            if a.empty_dev and path.startswith("/public"):
                assert body.get("data") == ({} if "site_settings" in path else []), f"{path}: unexpected data"
        print(f"PASS {method} {path} ({status})")
    print("Public HTTP smoke tests passed. Authenticated and real media/provider tests are separate.")

if __name__ == "__main__":
    main()
