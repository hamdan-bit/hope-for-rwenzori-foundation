"""Loopback-only synthetic reference-control acceptance; never submits live forms."""
import os
import pathlib
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect
assert os.environ.get("CI")=="true"
assert not (pathlib.Path(__file__).resolve().parents[2]/"supabase/.temp/project-ref").exists()
cases=0
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for width in (320,768,1440):
            for theme in ("light","dark"):
                context=browser.new_context(viewport={"width":width,"height":900},color_scheme=theme,reduced_motion="reduce",service_workers="block")
                context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc=="127.0.0.1:3001" else route.abort())
                page=context.new_page()
                page.goto("http://127.0.0.1:3001/uat08-fixtures/form-references",wait_until="networkidle")
                form=page.get_by_role("form",name="Synthetic reference form")
                native=form.get_by_label("Reference",exact=True)
                search=form.get_by_role("textbox",name="Search Reference options",exact=True)
                assert not native.evaluate("(e)=>e.checkValidity()")
                assert native.locator("option").count()==13
                search.fill("choice 12")
                expect(native.locator("option")).to_have_count(2)
                expect(form.get_by_role("status").filter(has_text="1 matching options.")).to_be_visible()
                search.press("Enter")
                expect(native).to_be_focused()
                native.select_option("synthetic-12")
                expect(search).to_have_value("")
                assert native.evaluate("(e)=>e.checkValidity()&&new FormData(e.form).get('reference')==='synthetic-12'")
                search.fill("choice 03")
                expect(native).to_have_value("synthetic-12")
                expect(native.locator("option")).to_have_count(3)
                search.fill("no authorized match")
                expect(form.get_by_role("status").filter(has_text="No matching options. Current selection retained.")).to_be_visible()
                expect(native).to_have_value("synthetic-12")
                assert native.evaluate("(e)=>new FormData(e.form).get('reference')==='synthetic-12'")
                form.get_by_role("button",name="Clear Reference search",exact=True).click()
                expect(search).to_be_focused()
                expect(native.locator("option")).to_have_count(13)
                optional=form.get_by_label("Optional reference",exact=True)
                assert optional.evaluate("(e)=>e.checkValidity()&&new FormData(e.form).get('optional_reference')===''")
                optional.select_option("synthetic-2")
                expect(optional).to_have_value("synthetic-2")
                expect(form.get_by_label("Disabled reference",exact=True)).to_be_disabled()
                expect(form.get_by_role("textbox",name="Search Disabled reference options",exact=True)).to_be_disabled()
                expect(form.get_by_role("textbox",name="Search Short reference options",exact=True)).to_have_count(0)
                assert form.evaluate("(e)=>JSON.stringify([...new FormData(e).keys()].sort())===JSON.stringify(['optional_reference','reference','short_reference'])")
                search.fill("choice 01")
                form.get_by_role("button",name="Reset sample").click()
                expect(native).to_have_value("")
                expect(optional).to_have_value("")
                expect(search).to_have_value("")
                assert not native.evaluate("(e)=>e.checkValidity()")
                assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                cases+=1
                context.close()
    finally:
        browser.close()
print(f"HFRF_UI_FORM_REFERENCES cases={cases} filtered_options=pass native_required=pass exact_formdata=pass selected_retained=pass no_match=pass clear=pass reset=pass disabled_fieldset=pass short_list=pass responsive=pass themes=pass")
