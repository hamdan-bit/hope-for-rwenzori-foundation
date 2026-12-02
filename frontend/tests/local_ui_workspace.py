"""Exercise actual workspace presentation components on disposable offline CI fixtures."""
import os
import pathlib
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect
assert os.environ.get("CI")=="true"
assert not (pathlib.Path(__file__).resolve().parents[2]/"supabase/.temp/project-ref").exists()
BASE="http://127.0.0.1:3001/uat08-fixtures/"
cases=0
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for width in (390,768,1440):
            for theme in ("light","dark"):
                context=browser.new_context(viewport={"width":width,"height":900},color_scheme=theme,reduced_motion="reduce",service_workers="block")
                context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc=="127.0.0.1:3001" else route.abort())
                page=context.new_page()
                for route,title in (("overview","Foundation overview"),("overview-empty","Foundation overview"),("finance","Budgets"),("operations","Programmes"),("analytics","Analytics")):
                    page.goto(BASE+route,wait_until="networkidle")
                    expect(page.get_by_role("heading",level=1,name=title,exact=True)).to_be_visible()
                    assert page.locator("h1").count()==1
                    assert page.locator("main").count()==1
                    assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1"),route
                    if route.startswith("overview"):
                        directory=page.locator(".hfrf-directory-grid")
                        expect(directory).to_be_visible()
                        links=directory.get_by_role("link").evaluate_all("(els)=>els.map(x=>x.getAttribute('href'))")
                        assert sorted(links)==sorted(["/admin/homepage","/admin/pages","/admin/articles","/admin/stories","/admin/navigation","/admin/seo"])
                        metrics=page.get_by_role("region",name="Your workspace metrics")
                        assert metrics.locator(".hfrf-metric-card").count()==(3 if route=="overview" else 2)
                        if route=="overview-empty":
                            expect(page.get_by_role("alert").filter(has_text="Service unavailable")).to_be_visible()
                    if route=="finance":
                        expect(page.get_by_text("Live payments are disabled.",exact=False)).to_be_visible()
                        expect(page.get_by_role("region",name="Finance registers")).to_be_visible()
                        assert page.locator(".hfrf-action-grid > [data-slot=card]").count()==2
                    if route=="operations":
                        expect(page.get_by_role("region",name="Authorized actions")).to_be_visible()
                        expect(page.get_by_role("region",name="Authorized registers")).to_be_visible()
                        expect(page.get_by_role("button",name="Create programme",exact=True)).to_be_visible()
                        expect(page.get_by_text("Synthetic programme",exact=False).first).to_be_visible()
                    if route=="analytics":
                        expect(page.get_by_text("No approved data",exact=True)).to_be_visible()
                        assert page.locator(".hfrf-horizontal-bar").count()==2
                        assert page.locator(".hfrf-horizontal-bar").first.evaluate("(e)=>getComputedStyle(e).animationName")=="none"
                    cases+=1
                context.close()
    finally:
        browser.close()
print(f"HFRF_UI_WORKSPACE cases={cases} dashboard=pass module_headers=pass permission_filtered_directory=pass unavailable_data=pass finance=pass operations=pass analytics=pass responsive=pass themes=pass reduced_motion=pass")
