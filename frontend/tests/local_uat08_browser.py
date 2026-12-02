"""UAT-08 local browser interaction and WCAG subset; no credentials or network.
Public pages use the normal offline build. Workspace components are rendered in
a separate test-only build, not authenticated pages. Never submit valid forms.
"""
import json
import math
import os
import pathlib
import sys
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect

assert os.environ.get("CI") == "true"
ROOT = pathlib.Path(__file__).resolve().parents[2]
assert not (ROOT / "supabase/.temp/project-ref").exists()
mode = sys.argv[1]
assert mode in ("public", "fixtures")
port = 3000 if mode == "public" else 3001
BASE = f"http://127.0.0.1:{port}"
AXE = pathlib.Path(os.environ["HFRF_AXE_JS"]).resolve()
assert AXE.is_file()
ROUTES = ("/", "/staff/login", "/donor/login", "/donor/signup", "/contact", "/get-involved", "/newsletter", "/campaigns", "/impact") if mode == "public" else ("/uat08-fixtures/staff", "/uat08-fixtures/donor")
TAGS = ["wcag2a","wcag2aa","wcag21a","wcag21aa","wcag22a","wcag22aa"]
results, failures = [], []
def check(value, label, errors):
    if not value:
        errors.append(label)
def ratio_pairs(page):
    return page.evaluate("""() => {
      const css=getComputedStyle(document.documentElement);
      const lum=name=>{let h=css.getPropertyValue('--'+name).trim();
       // CSS minifiers shorten opaque white to #fff. Expand valid short hex.
       if(!CSS.supports('color',h))return null;
       const ctx=document.createElement('canvas').getContext('2d');
       if(!ctx)return null;
       ctx.fillStyle=h;h=ctx.fillStyle;
       if(/^#[0-9a-f]{3}$/i.test(h))h='#'+[...h.slice(1)].map(c=>c+c).join('');
       if(!/^#[0-9a-f]{6}$/i.test(h))return null;
       const n=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)/255).map(x=>x<=.04045?x/12.92:((x+.055)/1.055)**2.4);
       return .2126*n[0]+.7152*n[1]+.0722*n[2];};
      return [['foreground','background'],['card-foreground','card'],['primary-foreground','primary'],['secondary-foreground','secondary'],['muted-foreground','muted'],['muted-foreground','background'],['primary','background'],['primary','card'],['ring','background'],['border','background'],['border','card'],['control-border','background'],['control-border','card'],['control-border','muted']].map(([a,b])=>{const x=lum(a),y=lum(b);return {pair:a+'/'+b,ratio:x===null||y===null?null:Math.round((Math.max(x,y)+.05)/(Math.min(x,y)+.05)*100)/100};});
    }""")
def focus_scan(page):
    # Real sequential Tab traversal; bounded counts and no text/identity logging.
    page.evaluate("document.activeElement?.blur()")
    seen=set()
    obscured=0
    unnamed=0
    for _ in range(100):
        page.keyboard.press("Tab")
        state=page.evaluate("""() => {const e=document.activeElement;if(!e||e===document.body)return null;
         const r=e.getBoundingClientRect(),x=Math.min(innerWidth-1,Math.max(0,r.x+r.width/2)),y=Math.min(innerHeight-1,Math.max(0,r.y+r.height/2));
         const top=document.elementFromPoint(x,y);
         const key=[...document.querySelectorAll('*')].indexOf(e);
         const name=e.getAttribute('aria-label')||e.getAttribute('title')||e.textContent?.trim()||e.labels?.length||e.getAttribute('aria-labelledby');
         return {key,obscured:!(r.width&&r.height)||!top||!(top===e||e.contains(top)),unnamed:e.matches('a,button,input,select,textarea,summary')&&!name};}""")
        if state is None or state["key"] in seen:
            break
        seen.add(state["key"])
        obscured+=int(state["obscured"])
        unnamed+=int(state["unnamed"])
    return {"visited":len(seen),"center_obscured_review":obscured,"unnamed_review":unnamed}
def public_checks(page,path,width,errors):
    if path in ("/staff/login","/donor/login"):
        form=page.locator("main form").first
        email=form.locator("input[name=email]")
        password=form.locator("input[name=password]")
        email.fill("invalid")
        password.fill("synthetic-not-a-real-password")
        form.get_by_role("button",name="Sign in",exact=True).press("Enter")
        check(email.evaluate("(e)=>!e.validity.valid&&e.validity.typeMismatch&&document.activeElement===e&&!!e.validationMessage"),"native-invalid-email-focus",errors)
        check(password.get_attribute("autocomplete")=="current-password","password-autocomplete",errors)
        check(email.get_attribute("autocomplete")=="username","email-autocomplete",errors)
        email.clear();password.clear()
    if path in ("/donor/signup","/contact","/get-involved","/newsletter"):
        check(page.locator("main fieldset[disabled]").count()>=1,"disabled-intake",errors)
        check(page.locator("main").get_by_role("status").count()>=1,"disabled-intake-announcement",errors)
    if path=="/" and width==320:
        summary=page.get_by_label("Open navigation",exact=True)
        summary.press("Enter")
        check(summary.evaluate("(e)=>e.parentElement.open"),"mobile-navigation-keyboard-open",errors)
        check(page.get_by_role("navigation",name="Mobile navigation").is_visible(),"mobile-navigation-visible",errors)
        summary.press("Enter")
        check(not summary.evaluate("(e)=>e.parentElement.open"),"mobile-navigation-keyboard-close",errors)
def fixture_checks(page,path,width,errors):
    observations={}
    if path.endswith("/staff"):
        chart=page.get_by_role("img",name="2026-11-20: 0 recorded changes",exact=False)
        check(chart.count()==1,"chart-accessible-name",errors)
        region=page.get_by_role("region",name="Authorized content revisions scrollable table")
        check(region.count()==1 and region.get_by_role("table").count()==1,"table-region-and-semantics",errors)
        check(region.get_by_role("columnheader").count()==4,"table-headers",errors)
        if width==320:
            region.focus();region.press("ArrowRight")
            page.wait_for_timeout(250)
            check(region.evaluate("(e)=>e.scrollWidth>e.clientWidth&&e.scrollLeft>0"),"keyboard-table-scroll",errors)
        search=page.get_by_label("Search",exact=True)
        search.fill("Synthetic revision 12")
        expect(page.get_by_text("1 matching records",exact=False)).to_be_visible()
        check(region.get_by_role("row").count()==2,"table-search",errors)
        search.fill("")
        status=page.get_by_role("combobox",name="Status",exact=True)
        status.click()
        page.get_by_role("option",name="draft",exact=True).click()
        expect(page.get_by_text("6 matching records",exact=False)).to_be_visible()
        status.click()
        page.get_by_role("option",name="All statuses",exact=True).click()
        page.get_by_role("button",name="Next",exact=False).press("Enter")
        expect(page.get_by_text("Page 2 of 2",exact=False)).to_be_visible()
        check(page.get_by_role("status").filter(has_text="Loading dashboard").count()==1,"loading-status-semantics",errors)
        if width<1024:
            op=page.get_by_role("button",name="Open workspace navigation")
            op.press("Enter")
            dialog=page.get_by_role("dialog",name="Workspace navigation")
            expect(dialog).to_be_visible()
            close=dialog.get_by_role("button",name="Close navigation",exact=True)
            expect(close).to_be_focused()
            observations["drawer_focus_entered"]=close.evaluate("(e)=>document.activeElement===e")
            observations["drawer_modal"]=dialog.evaluate("(e)=>e.matches(':modal')")
            page.keyboard.press("Tab")
            check(dialog.evaluate("(e)=>e.contains(document.activeElement)"),"drawer-tab-contained",errors)
            page.keyboard.press("Escape")
            expect(dialog).not_to_be_visible()
            expect(op).to_have_attribute("aria-expanded","false")
            expect(op).to_be_focused()
            observations["drawer_escape_closed"]=True
            observations["drawer_focus_restored"]=True
            check(observations["drawer_focus_entered"] and observations["drawer_modal"],"drawer-focus-and-modality",errors)
            op.press("Enter")
            expect(close).to_be_focused()
            close.press("Enter")
            expect(op).to_be_focused()
            expect(op).to_have_attribute("aria-expanded","false")
            # Resize while open; desktop sidebar must replace the modal.
            op.press("Enter")
            expect(dialog).to_be_visible()
            page.set_viewport_size({"width":1440,"height":900})
            expect(dialog).not_to_be_visible()
            page.set_viewport_size({"width":width,"height":800 if width==320 else 900})
            expect(op).to_have_attribute("aria-expanded","false")
        else:
            check(page.locator("aside").get_by_role("navigation",name="Administrative workspace").is_visible(),"desktop-navigation",errors)
    else:
        check(page.get_by_label("Verified email",exact=True).get_attribute("readonly") is not None,"readonly-email",errors)
        check(page.get_by_label("Prefer anonymous acknowledgement").is_checked(),"privacy-checkbox",errors)
        check(page.get_by_text("UGX 9,007,199,254,740,993",exact=True).count()==1,"exact-money-rendering",errors)
        name=page.get_by_label("Display name",exact=True)
        name.clear()
        page.get_by_role("button",name="Save preferences",exact=True).press("Enter")
        check(name.evaluate("(e)=>e.validity.valueMissing&&document.activeElement===e&&!!e.validationMessage"),"profile-required-focus",errors)
        name.fill("Synthetic donor")
        carousel=page.get_by_role("region",name="Featured campaigns")
        check(carousel.get_by_role("button",name="Play automatic slides").is_disabled(),"reduced-motion-carousel",errors)
        carousel.focus();carousel.press("ArrowRight")
        expect(carousel.get_by_role("heading",name="Synthetic slide two")).to_be_visible()
        carousel.press("ArrowLeft")
        expect(carousel.get_by_role("heading",name="Synthetic slide one")).to_be_visible()
    check(page.get_by_role("alert").count()>=1,"error-state-announcement",errors)
    return observations
with sync_playwright() as p:
    browser=p.chromium.launch()
    try:
        for theme in ("light","dark"):
            for width,height in ((320,800),(768,900),(1440,900)):
                for path in ROUTES:
                    errors=[]
                    context=browser.new_context(viewport={"width":width,"height":height},color_scheme=theme,reduced_motion="reduce",service_workers="block")
                    blocked=[]
                    def guard(route):
                        req=route.request
                        if req.method!="GET" or urlparse(req.url).netloc!=f"127.0.0.1:{port}":
                            blocked.append(req.method)
                            route.abort()
                        else:
                            route.continue_()
                    context.route("**/*",guard)
                    page=context.new_page()
                    page.add_init_script("""window.__uat08Lcp=null;try{new PerformanceObserver(l=>{const e=l.getEntries().at(-1);if(e)window.__uat08Lcp=Math.round(e.startTime);}).observe({type:'largest-contentful-paint',buffered:true});}catch{}""")
                    try:
                        response=page.goto(BASE+path,wait_until="load",timeout=25000)
                        assert response and response.status==200
                        page.wait_for_function("(t)=>document.documentElement.classList.contains(t)",arg=theme)
                        expect(page.locator("main#main-content")).to_be_visible()
                        # Wait for the actual client theme toggle to hydrate.
                        expect(page.get_by_role("button",name="Switch to light mode" if theme=="dark" else "Switch to dark mode")).to_be_enabled()
                        page.keyboard.press("Tab")
                        check(page.evaluate("document.activeElement.textContent.trim()==='Skip to main content'"),"skip-first",errors)
                        page.keyboard.press("Enter")
                        check(page.evaluate("document.activeElement.id==='main-content'"),"skip-focus",errors)
                        check(page.locator("h1").count()==1,"heading",errors)
                        check(page.evaluate("document.documentElement.scrollWidth<=innerWidth+1"),"viewport-reflow",errors)
                        check(page.evaluate("matchMedia('(prefers-reduced-motion: reduce)').matches&&getComputedStyle(document.documentElement).scrollBehavior==='auto'"),"reduced-motion",errors)
                        page.add_script_tag(path=str(AXE))
                        audit=page.evaluate("(tags)=>axe.run(document,{runOnly:{type:'tag',values:tags}})",TAGS)
                        violations=[{"id":v["id"],"nodes":len(v["nodes"]),"targets":[n["target"] for n in v["nodes"]][:8]} for v in audit["violations"]]
                        if violations:errors.append("axe-violations")
                        pairs=ratio_pairs(page)
                        check(all(x["ratio"] is not None and x["ratio"]>=4.5 for x in pairs[:8]),"theme-text-contrast",errors)
                        check(all(x["ratio"] is not None and x["ratio"]>=3 for x in pairs[-3:]),"control-boundary-contrast",errors)
                        timing=page.evaluate("""()=>{const n=performance.getEntriesByType('navigation')[0];return {ttfb_ms:Math.round(n.responseStart),dom_ms:Math.round(n.domContentLoadedEventEnd),load_ms:Math.round(n.loadEventEnd),lcp_ms:window.__uat08Lcp};}""")
                        semantics=page.locator("main").aria_snapshot()
                        check("heading" in semantics,"accessibility-tree-heading",errors)
                        keyboard=focus_scan(page)
                        check(keyboard["visited"]>0,"tab-traversal",errors)
                        if mode=="public":
                            public_checks(page,path,width,errors);observations={}
                        else:
                            observations=fixture_checks(page,path,width,errors)
                        # CSS text enlargement proxy, not browser zoom or full 1.4.4 testing.
                        page.evaluate("document.documentElement.style.fontSize='200%'")
                        observations["text_enlargement_no_page_overflow"]=page.evaluate("document.documentElement.scrollWidth<=innerWidth+1")
                        check(not any(x!="GET" for x in blocked),"no-form-submission",errors)
                        result={"mode":mode,"route":path,"theme":theme,"width":width,"issues":violations,"incomplete":[{"id":v["id"],"nodes":len(v["nodes"])} for v in audit["incomplete"]],"contrast":pairs,"keyboard":keyboard,"review":observations,"lab":timing,"failed":errors}
                    except Exception as exc:
                        # Print only exception class, no HTML, URLs with query data or form data.
                        result={"mode":mode,"route":path,"theme":theme,"width":width,"failed":["exception:"+type(exc).__name__]}
                        errors=result["failed"]
                    finally:
                        context.close()
                    results.append(result)
                    if errors:failures.append((path,width,theme))
                    print("HFRF_UAT08_BROWSER "+json.dumps(result,sort_keys=True),flush=True)
    finally:
        browser.close()
print(f"HFRF_UAT08_BROWSER_SUMMARY mode={mode} cases={len(results)} failed={len(failures)}",flush=True)
assert len(results)==len(ROUTES)*6
if failures:
    sys.exit("UAT08 browser regressions: "+str(failures))
