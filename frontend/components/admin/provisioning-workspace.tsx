"use client";
import {useActionState,useId,useState} from "react";
import {identityAction} from "@/app/admin/identity-actions";
import {Button} from "@/components/ui/button";
import {Input,Select} from "@/components/ui/form-fields";
import {Card,CardContent,CardHeader,CardTitle} from "@/components/ui/card";
import type {IdentityData,ProvisioningRequest} from "@/lib/identity-model";

function CreateRequest({data}:{data:IdentityData}){
 const [s,act,pending]=useActionState(identityAction,{}),[role,setRole]=useState("");
 const fieldId=useId();
 const scoped=data.roles.find(r=>r.code===role)?.scoped;
 return <form action={act} className="hfrf-identity-form min-w-0 space-y-4">
 <input type="hidden" name="action" value="f0132_propose"/>
 <label className="block text-sm">Staff display name<Input name="display_name" required maxLength={120} autoComplete="off"/></label>
 <label className="block text-sm">Staff email address<Input name="email" type="email" required maxLength={254} autoComplete="off"/></label>
 <div className="min-w-0 space-y-1.5"><label htmlFor={fieldId+"-role"} className="block text-sm">Initial approved role</label><Select id={fieldId+"-role"} nativePopup name="role" required value={role} onChange={e=>setRole(e.target.value)}><option value="">Choose role</option>{data.roles.map(r=><option key={r.code} value={r.code}>{r.name}</option>)}</Select></div>
 <p className="text-xs text-muted-foreground" role="status">{data.roles.length?data.roles.length+" approved roles available.":"No assignable roles returned. Contact the platform owner; access rules remain unchanged."}</p>
 {scoped&&<div className="min-w-0 space-y-1.5"><label htmlFor={fieldId+"-scope"} className="block text-sm">Exact project scope</label><Select id={fieldId+"-scope"} nativePopup name="scope_id" required defaultValue=""><option value="">Choose scope</option>{data.scopes.map(x=><option key={x.id} value={x.id}>{x.project_id}</option>)}</Select></div>}
 <label className="block text-sm">Private approval reference (no personal information)<Input name="approval_ref" required maxLength={80} pattern="[A-Za-z0-9][A-Za-z0-9_.-]{0,79}"/></label>
 <label className="flex items-start gap-2 text-sm"><input name="verified" value="yes" type="checkbox" required/>I checked the proposed staff identity, role and project scope against the private approval register.</label>
 {s.error&&<p role="alert">{s.error}</p>}{s.message&&<p role="status">{s.message}</p>}
 <Button type="submit" className="h-auto min-h-11 max-w-full whitespace-normal break-words py-2 text-center" disabled={pending}>Submit account creation request</Button>
 </form>;
}
function Decide({row}:{row:ProvisioningRequest}){
 const [s,act,pending]=useActionState(identityAction,{});
 return <form action={act} className="hfrf-identity-form min-w-0 space-y-3">
 <input type="hidden" name="action" value="f0132_decide"/><input type="hidden" name="id" value={row.id}/><input type="hidden" name="fingerprint" value={row.fingerprint}/>
 <fieldset className="min-w-0 space-y-2">
  <legend className="text-sm font-semibold">Independent decision</legend>
  <label className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border p-3 text-sm"><input type="radio" name="decision" value="approved" required/>Approve request only</label>
  <label className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border p-3 text-sm"><input type="radio" name="decision" value="rejected" required/>Reject request</label>
 </fieldset>
 <label className="flex items-start gap-2 text-sm"><input name="verified" value="yes" type="checkbox" required/>I independently checked the proposed identity, approval reference, role and scope. This decision does not create or activate an account.</label>
 {s.error&&<p role="alert">{s.error}</p>}{s.message&&<p role="status">{s.message}</p>}
 <Button type="submit" className="h-auto min-h-11 max-w-full whitespace-normal break-words py-2 text-center" disabled={pending}>Record independent decision</Button></form>;
}
export function ProvisioningWorkspace({data,rows,request,review}:{data:IdentityData;rows:ProvisioningRequest[]|null;request:boolean;review:boolean}){
 return <section className="hfrf-identity-form min-w-0 space-y-4" aria-labelledby="provisioning-heading">
 <h2 id="provisioning-heading" className="text-2xl font-semibold">Staff account provisioning</h2>
 <p className="text-sm text-muted-foreground">Request and review only. Approval does not create a login, assign a role, send email or activate access. Credential setup and activation are not available in this stage.</p>
 {rows===null?<p role="alert">Provisioning requests are unavailable. Existing staff management remains below.</p>:<>
 {request&&<Card><CardHeader><CardTitle>Create staff account request</CardTitle></CardHeader><CardContent><CreateRequest data={data}/></CardContent></Card>}
 <h3 className="text-lg font-semibold">Provisioning requests (latest 100)</h3>
 {rows.map(r=><Card key={r.id}><CardContent className="space-y-3 p-4"><p className="font-semibold break-words">{r.display_name} · {r.status==="approved"?"Approved request — activation unavailable":r.status}</p><p className="break-all text-sm">{r.email}</p><p className="break-all text-sm">Role: {r.role} · Scope: {r.scope_id||"Global"}</p><p className="break-all text-sm">Approval reference: {r.approval_ref}</p>{review&&!r.own&&r.status==="pending"&&<Decide row={r}/>}</CardContent></Card>)}
 {!rows.length&&<p>No account provisioning requests.</p>}</>}
 </section>;
}
