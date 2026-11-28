"""Offline-backend smoke: anonymous browser and basic structural accessibility.
Run only against a disposable local Next.js production build at 127.0.0.1:3000.
No credentials, real records, payments, external network or form submission.
"""
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:3000"
UUID = "00000000-0000-4000-8000-000000000001"

with sync_playwright() as p:
    browser = p.chromium.launch()
    try:
        for width, height in [(390, 844), (1440, 900)]:
            context = browser.new_context(viewport={"width": width, "height": height})
            # No external calls from the browser (server uses the offline API configuration).
            context.route("**/*", lambda route: route.continue_()
                          if urlparse(route.request.url).netloc == "127.0.0.1:3000"
                          else route.abort())
            page = context.new_page()
            response = page.goto(BASE, wait_until="domcontentloaded")
            assert response and response.status == 200, "Homepage did not load"
            assert "noindex" in response.headers.get("x-robots-tag", "").lower()
            assert response.headers.get("x-frame-options", "").lower() == "deny"
            assert page.locator("main#main-content").count() == 1
            assert page.locator("h1").count() == 1
            assert page.locator("html").get_attribute("lang")
            assert page.locator("img:not([alt])").count() == 0
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth + 1"), "Horizontal overflow"
            for path, expected in [("/admin", "/staff/login"), ("/donor", "/donor/login")]:
                page.goto(BASE + path, wait_until="domcontentloaded")
                page.wait_for_url("**" + expected)
                assert urlparse(page.url).path == expected
            for path in ["/api/donor/receipt/" + UUID, "/api/staff-media/" + UUID]:
                result = context.request.get(BASE + path)
                assert result.status == 404, f"Unexpected anonymous response for {path}"
                assert "no-store" in result.headers.get("cache-control", "")
            result = context.request.get(BASE + "/api/health")
            assert result.status == 503 and result.json()["backend"] == "unavailable"
            context.close()
            print(f"Anonymous local smoke and basic structure passed: {width}x{height}")
    finally:
        browser.close()
