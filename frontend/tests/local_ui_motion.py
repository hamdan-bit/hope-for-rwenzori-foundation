"""Motion smoke on disposable offline frontend; no real data or external calls."""
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
BASE="http://127.0.0.1:3000"
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for motion in ("no-preference","reduce"):
            context=browser.new_context(viewport={"width":390,"height":844},reduced_motion=motion)
            context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc=="127.0.0.1:3000" else route.abort())
            page=context.new_page()
            page.goto(BASE,wait_until="domcontentloaded")
            sections=page.locator(".hfrf-scroll-reveal")
            assert sections.count()>=5
            assert page.locator(".hfrf-page-enter").count()==1
            sections.last.scroll_into_view_if_needed()
            assert sections.last.is_visible()
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth+1")
            assert page.locator("main").count()==1
            if motion=="reduce":
                assert sections.last.evaluate("(el)=>getComputedStyle(el).animationName")=="none"
                assert sections.last.evaluate("(el)=>getComputedStyle(el).opacity")=="1"
                assert page.locator(".hfrf-page-enter").evaluate("(el)=>getComputedStyle(el).animationName")=="none"
            assert page.locator(".hfrf-link-indicator[data-pending=true]").count()==0
            page.get_by_role("link",name="All campaigns",exact=True).click()
            page.wait_for_url("**/campaigns")
            assert page.locator("main").count()==1
            assert page.locator(".hfrf-link-indicator[data-pending=true]").count()==0
            context.close()
    finally:
        browser.close()
print("HFRF_UI_MOTION public_reveal=pass reduced_motion=pass visible_content=pass mobile_overflow=pass navigation=pass")
