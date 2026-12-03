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
                    menu=page.get_by_label("Open navigation",exact=True)
                    menu.press("Enter")
                    panel=page.get_by_role("navigation",name="Mobile navigation")
                    expect(panel).to_be_visible()
                    assert panel.evaluate("(e)=>getComputedStyle(e).animationName")==("none" if motion=="reduce" else "hfrf-menu-enter")
                    menu.press("Enter")
                    expect(panel).to_be_hidden()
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
                    toast=page.get_by_role("complementary",name="Action feedback")
                    expect(toast).to_be_visible()
                    expect(toast).to_have_attribute("data-kind","success")
                    expect(page.get_by_role("status").filter(has_text="Sample saved.")).to_be_visible()
                    if motion=="reduce":
                        assert toast.evaluate("(e)=>getComputedStyle(e).animationName")=="none"
                    page.get_by_role("button",name="Dismiss action feedback").click()
                    expect(toast).to_be_hidden()
                    expect(page.get_by_role("status").filter(has_text="Sample saved.")).to_be_visible()
                    page.get_by_role("button",name="Reject sample").click()
                    expect(toast).to_have_attribute("data-kind","error",timeout=10000)
                    expect(page.get_by_role("alert").filter(has_text="Sample action rejected.")).to_be_visible()
                    page.get_by_role("button",name="Dismiss action feedback").click()
                    page.goto(BASE+"/uat08-fixtures/staff",wait_until="networkidle")
                    opener=page.get_by_role("button",name="Open workspace navigation")
                    opener.click()
                    drawer=page.get_by_role("dialog",name="Workspace navigation")
                    expect(drawer).to_be_visible()
                    expect(drawer.get_by_role("button",name="Close navigation")).to_be_focused()
                    assert drawer.evaluate("(e)=>getComputedStyle(e).animationName")==("none" if motion=="reduce" else "hfrf-drawer-enter")
                    page.keyboard.press("Escape")
                    expect(drawer).to_be_hidden()
                    expect(opener).to_be_focused()
                    chart=page.get_by_role("img",name="2026-11-20: 0 recorded changes",exact=False)
                    expect(chart).to_be_visible()
                    assert chart.locator(".hfrf-chart-bar").count()==7
                    assert chart.locator(".hfrf-chart-bar").last.evaluate("(e)=>getComputedStyle(e).animationName")==("none" if motion=="reduce" else "hfrf-chart-grow")
                    region=page.get_by_role("region",name="Authorized content revisions scrollable table")
                    expect(region).to_be_visible()
                    assert region.get_by_role("table").get_attribute("class").find("hfrf-data-table")>=0
                    page.get_by_label("Search",exact=True).fill("Synthetic revision 12")
                    expect(region.get_by_role("row")).to_have_count(2)
                    page.get_by_role("button",name="Clear search",exact=True).click()
                    expect(page.get_by_text("12 matching records",exact=False)).to_be_visible()
                    status=page.get_by_role("combobox",name="Status",exact=True)
                    status.click()
                    expect(status).to_have_attribute("aria-expanded","true")
                    status.fill("review")
                    expect(page.get_by_role("option",name="in review",exact=True)).to_be_visible()
                    expect(page.get_by_role("option",name="draft",exact=True)).to_have_count(0)
                    status.press("Enter")
                    expect(status).to_have_value("in review")
                    expect(page.get_by_text("6 matching records",exact=False)).to_be_visible()
                    status.click()
                    status.fill("nonexistent")
                    expect(page.get_by_role("status").filter(has_text="No matching options.")).to_be_visible()
                    status.press("Escape")
                    expect(status).to_have_value("in review")
                    expect(status).to_have_attribute("aria-expanded","false")
                    status.press("ArrowDown")
                    expect(status).to_have_attribute("aria-expanded","true")
                    status.press("ArrowUp")
                    status.press("Enter")
                    expect(status).to_have_value("draft")
                    page.get_by_role("button",name="Remove status filter",exact=True).click()
                    expect(status).to_have_value("All statuses")
                    expect(page.get_by_text("12 matching records",exact=False)).to_be_visible()
                    rows=page.get_by_role("combobox",name="Rows",exact=True)
                    rows.click()
                    page.get_by_role("option",name="20",exact=True).click()
                    expect(region.get_by_role("row")).to_have_count(13)
                    rows.click()
                    rows.press("Tab")
                    expect(rows).to_have_attribute("aria-expanded","false")
                    search=page.get_by_label("Search",exact=True)
                    search.fill("no such synthetic record")
                    expect(page.get_by_text("No records match your filters.")).to_be_visible()
                    page.get_by_role("button",name="Reset filters",exact=True).click()
                    expect(search).to_have_value("")
                    expect(page.get_by_text("12 matching records",exact=False)).to_be_visible()
                    native=page.get_by_label("Reference selection",exact=True)
                    assert native.evaluate("(e)=>!e.checkValidity()")
                    native.select_option("synthetic-b")
                    assert native.evaluate("(e)=>e.checkValidity()&&new FormData(e.form).get('reference')==='synthetic-b'")
                    native.evaluate("(e)=>e.form.reset()")
                    expect(native).to_have_value("")
                    assert native.locator("option[value=unavailable]").is_disabled()
                    if motion=="reduce":
                        assert status.evaluate("(e)=>getComputedStyle(e.parentElement.querySelector('.hfrf-picker-menu')).transitionDuration.split(',').every(x=>parseFloat(x)<=.00001) || getComputedStyle(e.parentElement.querySelector('.hfrf-picker-menu')).transitionProperty==='none'")
                    assert page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                context.close()
    finally:
        browser.close()
print("HFRF_UI_MOTION "+("public_reveal=pass reduced_motion=pass mobile_overflow=pass navigation=pass themes=pass disclosure=pass" if mode=="public" else "real_pending_navigation=pass real_form_pending=pass submit_lock=pass progress_cleanup=pass reduced_motion=pass themes=pass toast_success=pass toast_error=pass toast_dismiss=pass drawer_focus=pass table_filter=pass chart_motion=pass semantic_search=pass selection_keyboard=pass selection_empty=pass filter_reset=pass rows_per_page=pass native_form_contract=pass"))
