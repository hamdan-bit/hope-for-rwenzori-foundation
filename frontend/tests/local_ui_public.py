"""Public redesign acceptance using normal offline routes and disposable content fixture."""
import os
import pathlib
import sys
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect
assert os.environ.get("CI")=="true"
assert not (pathlib.Path(__file__).resolve().parents[2]/"supabase/.temp/project-ref").exists()
mode=sys.argv[1]
assert mode in ("public","fixtures")
port=3000 if mode=="public" else 3001
base=f"http://127.0.0.1:{port}"
cases=0
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for width in (320,768,1440):
            for theme in ("light","dark"):
                for motion in ("reduce","no-preference"):
                    context=browser.new_context(viewport={"width":width,"height":900},color_scheme=theme,reduced_motion=motion,service_workers="block")
                    context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc==f"127.0.0.1:{port}" else route.abort())
                    page=context.new_page()
                    page.goto(base+("/" if mode=="public" else "/uat08-fixtures/public-content"),wait_until="networkidle")
                    expect(page.get_by_role("region",name="Featured campaigns")).to_be_visible()
                    assert page.locator("h1").count()==1
                    assert page.locator("main").count()==1
                    assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                    if width<1280:
                        summary=page.get_by_label("Open navigation",exact=True)
                        summary.press("Enter")
                        mobile=page.get_by_role("navigation",name="Mobile navigation")
                        expect(mobile).to_be_visible()
                        mobile.get_by_role("link",name="Programmes",exact=True).focus()
                        page.keyboard.press("Escape")
                        expect(mobile).to_be_hidden()
                        expect(summary).to_be_focused()
                        if mode=="public":
                            summary.press("Enter")
                            mobile.get_by_role("link",name="Programmes",exact=True).click()
                            page.wait_for_url("**/programmes")
                            expect(mobile).to_be_hidden()
                            expect(page.locator(".hfrf-public-page-heading h1")).to_be_visible()
                            page.goto(base+"/",wait_until="networkidle")
                    if mode=="public":
                        expect(page.get_by_role("heading",name="Active campaigns",exact=True)).to_be_visible()
                        expect(page.get_by_role("heading",name="Impact, backed by evidence",exact=True)).to_be_visible()
                        assert page.locator("main fieldset[disabled]").count()>=1
                        expect(page.get_by_role("contentinfo")).to_be_visible()
                        page.get_by_role("link",name="All campaigns",exact=True).click()
                        page.wait_for_url("**/campaigns")
                        expect(page.locator(".hfrf-public-page-heading h1")).to_be_visible()
                        assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                    else:
                        hero=page.get_by_role("region",name="Featured campaigns")
                        expect(hero.get_by_role("heading",name="Synthetic feature one")).to_be_visible()
                        hero.get_by_role("button",name="Next slide").click()
                        expect(hero.get_by_role("heading",name="Synthetic feature two")).to_be_visible()
                        expect(hero.get_by_role("button",name="Show slide 2 of 2")).to_have_attribute("aria-current","true")
                        assert hero.locator(".hfrf-slide-copy").evaluate("(e)=>getComputedStyle(e).animationName")==("none" if motion=="reduce" else "hfrf-slide-enter")
                        if motion=="reduce":
                            expect(hero.get_by_role("button",name="Play automatic slides")).to_be_disabled()
                        cards=page.locator(".hfrf-public-card")
                        assert cards.count()==4
                        progress=page.get_by_role("progressbar")
                        assert progress.count()==1 and progress.get_attribute("value")=="50"
                        expect(page.get_by_text("UGX 9,007,199,254,740,993 net confirmed",exact=True)).to_be_visible()
                        expect(page.get_by_text("Verified progress unavailable.",exact=True)).to_be_visible()
                        expect(page.get_by_text("The content service could not be reached. Please try again later.",exact=True)).to_be_visible()
                        assert page.locator("main fieldset[disabled]").count()==1
                        assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                    cases+=1
                    context.close()
    finally:
        browser.close()
print(f"HFRF_UI_PUBLIC mode={mode} cases={cases} responsive=pass themes=pass reduced_motion=pass mobile_menu=pass "+("hero=pass article_header=pass disabled_intake=pass" if mode=="public" else "carousel=pass cards=pass exact_amount=pass unavailable_progress=pass disabled_intake=pass"))
