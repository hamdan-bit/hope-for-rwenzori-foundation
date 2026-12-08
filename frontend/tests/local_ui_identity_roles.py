"""Actual identity/provisioning presentation regression; never submit an account request."""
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
                context=browser.new_context(viewport={"width":width,"height":900},color_scheme=theme,service_workers="block")
                context.route("**/*",lambda route:route.continue_() if urlparse(route.request.url).netloc=="127.0.0.1:3001" else route.abort())
                page=context.new_page()
                for empty in (False,True):
                    page.goto("http://127.0.0.1:3001/uat08-fixtures/role-catalog"+("-empty" if empty else ""),wait_until="networkidle")
                    expect(page.get_by_role("heading",name="Synthetic identity controls")).to_be_visible()
                    for name in ("Initial approved role","Approved role"):
                        role=page.get_by_role("combobox",name=name,exact=True)
                        expect(role).to_be_visible()
                        assert role.evaluate("(e)=>getComputedStyle(e).appearance")=="auto"
                        assert role.evaluate("(e)=>e.tagName==='SELECT'&&e.required&&!e.checkValidity()&&e.name==='role'")
                        actual=role.locator("option").evaluate_all("(els)=>els.map(e=>e.value)")
                        assert actual==[""]+([] if empty else ["staff_synthetic_"+str(i).zfill(2) for i in range(1,48)])
                        form=role.locator("xpath=ancestor::form")
                        if empty:
                            expect(form.get_by_role("status").filter(has_text="No assignable roles returned")).to_be_visible()
                            continue
                        expect(form.get_by_role("status").filter(has_text="47 approved roles available.")).to_be_visible()
                        role.select_option("staff_synthetic_47")
                        expect(role).to_have_value("staff_synthetic_47")
                        scope=form.get_by_role("combobox",name="Exact project scope",exact=True)
                        expect(scope).to_be_visible()
                        assert scope.evaluate("(e)=>getComputedStyle(e).appearance==='auto'&&e.required&&!e.checkValidity()")
                        scope.select_option("synthetic-scope")
                        assert role.evaluate("(e)=>{const d=new FormData(e.form);return d.get('role')==='staff_synthetic_47'&&d.get('scope_id')==='synthetic-scope'}")
                        role.select_option("staff_synthetic_01")
                        expect(scope).to_have_count(0)
                        assert role.evaluate("(e)=>new FormData(e.form).get('role')==='staff_synthetic_01'&&!new FormData(e.form).has('scope_id')")
                        role.focus()
                        role.press("ArrowDown")
                        expect(role).to_have_value("staff_synthetic_02")
                    for approve_label,reject_label in (("Approve request only","Reject request"),("Approve and apply","Reject")):
                        approve=page.get_by_role("radio",name=approve_label,exact=True)
                        reject=page.get_by_role("radio",name=reject_label,exact=True)
                        expect(approve).to_be_visible()
                        expect(reject).to_be_visible()
                        expect(approve).not_to_be_checked()
                        expect(reject).not_to_be_checked()
                        form=approve.locator("xpath=ancestor::form")
                        form.get_by_role("checkbox").check()
                        assert approve.evaluate("(e)=>!e.form.checkValidity()&&!new FormData(e.form).has('decision')")
                        approve.check()
                        assert approve.evaluate("(e)=>e.form.checkValidity()&&new FormData(e.form).get('decision')==='approved'")
                        expect(reject).not_to_be_checked()
                        reject.check()
                        assert reject.evaluate("(e)=>e.form.checkValidity()&&new FormData(e.form).get('decision')==='rejected'")
                        expect(approve).not_to_be_checked()
                    dimensions=page.evaluate("""()=>({width:innerWidth,scrollWidth:document.documentElement.scrollWidth,overflow:[...document.querySelectorAll('main *')].filter(e=>{const r=e.getBoundingClientRect();return r.width>0&&(r.right>innerWidth+1||r.left< -1)}).slice(0,10).map(e=>({tag:e.tagName,className:typeof e.className==='string'?e.className:'',width:Math.round(e.getBoundingClientRect().width),right:Math.round(e.getBoundingClientRect().right)}))})""")
                    assert dimensions["scrollWidth"]<=dimensions["width"]+1,(width,theme,empty,dimensions)
                    cases+=1
                context.close()
    finally:
        browser.close()
print(f"HFRF_UI_IDENTITY_ROLES cases={cases} full_catalog=pass native_popup=pass required=pass scoped_selection=pass exact_formdata=pass keyboard=pass empty_catalog=pass responsive=pass themes=pass explicit_review_decisions=pass")
