"""F012 local browser accessibility and navigation timing audit.
Disposable loopback only; no account login or external requests. Automated checks
are a subset of WCAG 2.2 AA, not a certification or real-user field metrics.
"""
import json
import os
import pathlib
import sys
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

BASE = "http://127.0.0.1:3000"
AXE = pathlib.Path(os.environ["HFRF_AXE_JS"]).resolve()
assert AXE.is_file(), "Pinned axe-core script required"
ROUTES = ("/", "/staff/login", "/donor/login", "/donor/signup")
VIEWPORTS = ((320, 800), (1440, 900))
THEMES = ("light", "dark")
TAG_LIST = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22a", "wcag22aa"]
results, failures = [], []

with sync_playwright() as p:
    browser = p.chromium.launch()
    try:
        for theme in THEMES:
            for width, height in VIEWPORTS:
                for path in ROUTES:
                    context = browser.new_context(viewport={"width": width, "height": height},
                                                  color_scheme=theme, reduced_motion="reduce")
                    try:
                        context.route("**/*", lambda route: route.continue_()
                                      if urlparse(route.request.url).netloc == "127.0.0.1:3000"
                                      else route.abort())
                        page = context.new_page()
                        response = page.goto(BASE + path, wait_until="load", timeout=25000)
                        assert response and response.status == 200, "Unexpected page response"
                        page.wait_for_function("(theme) => document.documentElement.classList.contains(theme)", arg=theme)
                        page.locator("main#main-content").wait_for()
                        page.keyboard.press("Tab")
                        focus_text = page.evaluate("document.activeElement.textContent.trim()")
                        skip_ok = focus_text == "Skip to main content"
                        if skip_ok:
                            page.keyboard.press("Enter")
                            skip_ok = page.evaluate("document.activeElement.id === 'main-content'")
                        page.add_script_tag(path=str(AXE))
                        audit = page.evaluate("(tags) => axe.run(document, {runOnly:{type:'tag',values:tags}})", TAG_LIST)
                        issues = [{"id": v["id"], "impact": v["impact"], "nodes": len(v["nodes"])}
                                  for v in audit["violations"]]
                        layout_ok = page.evaluate("document.documentElement.scrollWidth <= innerWidth + 1")
                        title_ok = page.locator("h1").count() == 1
                        timings = page.evaluate("""() => {
                          const n=performance.getEntriesByType('navigation')[0];
                          return {ttfb_ms:Math.round(n.responseStart),dom_ms:Math.round(n.domContentLoadedEventEnd),load_ms:Math.round(n.loadEventEnd)};
                        }""")
                        result = {"route": path, "viewport": width, "theme": theme,
                                  "skip_focus": skip_ok, "reflow": layout_ok, "single_h1": title_ok,
                                  "violations": issues, "incomplete_rules": len(audit["incomplete"]),
                                  "lab_navigation": timings}
                        results.append(result)
                        print("HFRF_A11Y " + json.dumps(result, sort_keys=True), flush=True)
                        if issues or not (skip_ok and layout_ok and title_ok):
                            failures.append(path + " " + str(width) + " " + theme)
                    finally:
                        context.close()
    finally:
        browser.close()
print(f"HFRF_A11Y_SUMMARY cases={len(results)} failed={len(failures)}")
if failures:
    sys.exit("Accessibility regression: " + ", ".join(failures))
