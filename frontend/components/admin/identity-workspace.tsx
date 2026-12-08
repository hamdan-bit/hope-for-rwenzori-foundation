"use client";
import {WorkspaceHeader} from "@/components/admin/workspace-header";
import {useActionState,useId,useState} from "react";
import {identityAction} from "@/app/admin/identity-actions";
import {Button} from "@/components/ui/button";
import {Input,Select} from "@/components/ui/form-fields";
import {Card,CardContent,CardHeader,CardTitle} from "@/components/ui/card";
import type {IdentityData,StaffChange} from "@/lib/identity-model";
function Proposal({data}:{data:IdentityData}){
 const [s,act,pending]=useActionState(identityAction,{}),[op,setOp]=useState("onboard"),[role,setRole]=useState("");
 const fieldId=useId();
 const needsRole=["onboard","grant","revoke"].includes(op),scoped=data.roles.find(r=>r.code===role)?.scoped;
 return <form action={act} className="hfrf-identity-form min-w-0 space-y-4">
 <input type="hidden" name="action" value="f013_propose"/>
 <label className="block text-sm">Operation<Select nativePopup name="operation" value={op} onChange={e=>{setOp(e.target.value);setRole("");}}><option value="onboard">Onboard confirmed Auth identity</option><option value="grant">Assign role</option><option value="revoke">Revoke role</option><option value="suspend">Suspend staff</option><option value="reactivate">Reactivate staff</option><option value="revoke_sessions">Revoke application sessions</option></Select></label>
 <label className="block text-sm">Target Auth user UUID<Input name="target_user" required maxLength={36}/></label>
 {op==="onboard"&&<label className="block text-sm">Approved display name<Input name="display_name" required maxLength={120}/></label>}
 {needsRole&&<div className="min-w-0 space-y-1.5"><label htmlFor={fieldId+"-role"} className="block text-sm">Approved role</label><Select id={fieldId+"-role"} nativePopup name="role" required value={role} onChange={e=>setRole(e.target.value)}><option value="">Choose role</option>{data.roles.map(r=><option key={r.code} value={r.code}>{r.name} ({r.code})</option>)}</Select></div>}
 {needsRole&&<p className="text-xs text-muted-foreground" role="status">{data.roles.length?data.roles.length+" approved roles available.":"No assignable roles returned. Contact the platform owner; access rules remain unchanged."}</p>}
 {needsRole&&scoped&&<div className="min-w-0 space-y-1.5"><label htmlFor={fieldId+"-scope"} className="block text-sm">Exact project scope</label><Select id={fieldId+"-scope"} nativePopup name="scope_id" required defaultValue=""><option value="">Choose scope</option>{data.scopes.map(x=><option key={x.id} value={x.id}>{x.project_id} · {x.id}</option>)}</Select></div>}
 <label className="block text-sm">Private approval record reference (no personal information)<Input name="approval_ref" required maxLength={80} pattern="[A-Za-z0-9][A-Za-z0-9_.-]{0,79}"/></label>
 <label className="flex items-start gap-2 text-sm"><input name="verified" value="yes" type="checkbox" required/>I verified identity and owner approval through the private access register; no self-assignment.</label>
 {s.error&&<p role="alert">{s.error}</p>}{s.message&&<p role="status">{s.message}</p>}
 <Button type="submit" className="h-auto min-h-11 max-w-full whitespace-normal break-words py-2 text-center" disabled={pending}>Submit for independent review</Button></form>;
}
function Review({row}:{row:StaffChange}){
 const [s,act,pending]=useActionState(identityAction,{});
 return <form action={act} className="hfrf-identity-form min-w-0 space-y-3"><input type="hidden" name="action" value="f013_decide"/><input type="hidden" name="id" value={row.id}/><input type="hidden" name="fingerprint" value={row.fingerprint}/>
 <fieldset className="min-w-0 space-y-2">
  <legend className="text-sm font-semibold">Decision</legend>
  <label className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border p-3 text-sm"><input type="radio" name="decision" value="approved" required/>Approve and apply</label>
  <label className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border p-3 text-sm"><input type="radio" name="decision" value="rejected" required/>Reject</label>
 </fieldset>
 <label className="flex items-start gap-2 text-sm"><input name="verified" value="yes" type="checkbox" required/>I independently verified identity, owner approval, role and scope. I am not the requester or target.</label>
 {s.error&&<p role="alert">{s.error}</p>}{s.message&&<p role="status">{s.message}</p>}<Button type="submit" className="h-auto min-h-11 max-w-full whitespace-normal break-words py-2 text-center" disabled={pending}>Record decision</Button></form>;
}
export function IdentityWorkspace({data,request,review,showHeader=true}:{data:IdentityData;request:boolean;review:boolean;showHeader?:boolean}){
 return <div className="hfrf-module min-w-0 space-y-5">{showHeader&&<WorkspaceHeader title={"Users & Roles"} group="System" description={"Staff access governance. Create and confirm Auth identities separately using the trusted Auth console; never enter passwords, MFA secrets or tokens here. Platform administrator and reviewer assignments are owner-managed. Changes require an independent decision."}/> }
 {request&&<Card><CardHeader><CardTitle>Staff change request</CardTitle></CardHeader><CardContent><Proposal data={data}/></CardContent></Card>}
 <Card><CardHeader><CardTitle>Staff directory (latest authorized page, up to 100)</CardTitle></CardHeader><CardContent className="hfrf-identity-form min-w-0 space-y-3">{data.users.map(u=><section key={u.id} className="rounded-lg border p-3"><h2 className="font-semibold break-words">{u.display_name} · {u.status}</h2><p className="break-all text-xs">{u.id}</p><ul className="text-sm">{u.roles.map((r,i)=><li key={i} className="break-all">{r.role} · {r.scope_id||"Global"}</li>)}</ul></section>)}{!data.users.length&&<p>No staff profiles.</p>}</CardContent></Card>
 <h2 className="text-xl font-semibold">Change requests (pending first, up to 100)</h2>
 {data.requests.map(r=><Card key={r.id}><CardContent className="space-y-3 p-4"><p className="font-semibold">{r.operation.replaceAll("_"," ")} · {r.status}</p><p className="break-all text-sm">Target: {r.target_user}</p>{r.display_name&&<p className="break-words">{r.display_name}</p>}<p className="break-all text-sm">Role: {r.role||"None"} · Scope: {r.scope_id||"Global / not applicable"}</p><p className="break-all text-sm">Approval reference: {r.approval_ref}</p><p className="break-all text-xs">Fingerprint: {r.fingerprint}</p>{review&&!r.own&&!r.self_target&&r.status==="pending"&&<Review row={r}/>}</CardContent></Card>)}{!data.requests.length&&<p>No staff change requests.</p>}</div>;
}
