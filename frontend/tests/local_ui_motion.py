"""Real navigation and submit-state browser tests on isolated loopback builds."""
import os
import pathlib
import sys
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect
assert os.environ.get("CI")=="true"
assert not (pathlib.Path(__file__).resolve().parents[2]/"supabase/.temp/project-ref").exists()
mode=sys.argv[1] if len(sys.argv)>1 else "public"
assert mode in ("public","fixtures")
port=3000 if mode=="public" else 3001
BASE=f"http://127.0.0.1:{port}"
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for motion in ("no-preference","reduce"):
            for theme in ("light","dark"):
                context=browser.new_context(viewport={"width":390,"height":844},reduced_motion=motion,color_scheme=theme,service_workers="block")
                context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc==f"127.0.0.1:{port}" else route.abort())
                page=context.new_page()
                if mode=="public":
                    page.goto(BASE,wait_until="domcontentloaded")
                    sections=page.locator("main > .hfrf-page-enter > .hfrf-scroll-reveal")
                    assert sections.count()>=5
                    sections.last.scroll_into_view_if_needed()
                    expect(sections.last).to_be_visible()
                    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth+1")
                    assert page.locator("main").count()==1
                    if motion=="reduce":
                        assert sections.last.evaluate("(el)=>getComputedStyle(el).animationName")=="none"
                        assert sections.last.evaluate("(el)=>getComputedStyle(el).opacity")=="1"
                        assert page.locator(".hfrf-page-enter").evaluate("(el)=>getComputedStyle(el).animationName")=="none"
                    page.get_by_role("link",name="All campaigns",exact=True).click()
                    page.wait_for_url("**/campaigns")
                    expect(page.locator(".hfrf-route-progress")).to_be_hidden()
                    assert page.locator("main").count()==1
                else:
                    page.goto(BASE+"/ui-motion-fixture/start",wait_until="networkidle")
                    link=page.get_by_role("link",name="Open sample workspace",exact=True)
                    link.click()
                    expect(page.locator(".hfrf-route-progress")).to_be_visible(timeout=5000)
                    if motion=="reduce":
                        assert page.locator(".hfrf-route-progress").evaluate("(e)=>getComputedStyle(e,'::before').animationName")=="none"
                    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth+1")
                    expect(page.get_by_role("heading",name="Sample workspace ready")).to_be_visible()
                    expect(page.locator(".hfrf-route-progress")).to_be_hidden()
                    button=page.get_by_role("button",name="Save sample",exact=True)
                    button.click()
                    expect(button).to_have_attribute("data-form-pending","true",timeout=5000)
                    expect(button).to_be_disabled()
                    expect(button).to_have_attribute("aria-busy","true")
                    if motion=="reduce":
                        assert button.evaluate("(e)=>getComputedStyle(e,'::before').animationName")=="none"
                    expect(button).to_be_enabled(timeout=10000)
                    expect(button).not_to_have_attribute("data-form-pending","true")
                context.close()
    finally:
        browser.close()
print("HFRF_UI_MOTION "+("public_reveal=pass reduced_motion=pass mobile_overflow=pass navigation=pass themes=pass" if mode=="public" else "real_pending_navigation=pass real_form_pending=pass submit_lock=pass progress_cleanup=pass reduced_motion=pass themes=pass"))
