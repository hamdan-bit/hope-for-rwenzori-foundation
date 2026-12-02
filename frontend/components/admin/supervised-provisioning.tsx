"use client";
import {useActionState,useState} from "react";
import {supervisedDecision} from "@/app/staff/provisioning/actions";
import {Button} from "@/components/ui/button";
import {Input,Select} from "@/components/ui/form-fields";
type State={message?:string;error?:string;reference?:string;fingerprint?:string};
export function SupervisedProvisioning({request,review}:{request:boolean;review:boolean}){
 const [state,act,pending]=useActionState(supervisedDecision,{} as State);
 const [operation,setOperation]=useState(request?"execute":"issue");
 return <section className="space-y-3 rounded-xl border p-4" aria-labelledby="supervised-provisioning"><h3 id="supervised-provisioning" className="font-semibold">Supervised account execution and recovery</h3><p className="text-sm text-muted-foreground">Verify the recipient in person. Never request their password, private enrollment secret or authenticator key.</p><form action={act} className="space-y-3">
 <label className="block text-sm">Operation<Select name="action" value={operation} onChange={e=>setOperation(e.target.value)}>{request&&<><option value="execute">Create approved Auth identity</option><option value="recovery_propose">Propose recovery for activated staff</option></>}{review&&<><option value="issue">Register recipient digest</option><option value="activate">Approve bound staff activation</option><option value="recovery_review">Review recovery request</option></>}</Select></label>
 <label className="block text-sm">{operation==="recovery_propose"?"Target staff identity reference":"Approved request reference"}<Input name="request_id" required maxLength={36} autoComplete="off"/></label>
 {operation==="issue"&&<><label className="block text-sm">Purpose<Select name="kind"><option value="activation">Initial activation</option><option value="recovery">Password recovery</option></Select></label><label className="block text-sm">Recipient-generated digest (not the private secret)<Input name="digest" required maxLength={64} pattern="[a-f0-9]{64}" autoComplete="off"/></label></>}
 {["issue","recovery_propose"].includes(operation)&&<label className="block text-sm">Private independent proof reference<Input name="proof_ref" required maxLength={80} autoComplete="off"/></label>}
 {operation==="recovery_review"&&<><label className="block text-sm">Request fingerprint<Input name="fingerprint" required maxLength={64} pattern="[a-f0-9]{64}" autoComplete="off"/></label><label className="block text-sm">Independent decision<Select name="decision" defaultValue="rejected"><option value="rejected">Reject</option><option value="approved">Approve recovery request only</option></Select></label></>}
 <label className="flex items-start gap-2 text-sm"><input type="checkbox" name="verified" value="yes" required/>I verified the current approved request, identity evidence and independent authorization for this operation.</label><Button type="submit" disabled={pending}>Submit supervised operation</Button></form>
 {state.error&&<p role="alert">{state.error}</p>}{state.message&&<p role="status">{state.message}</p>}{state.reference&&<p className="break-all text-sm">Recovery reference: {state.reference}</p>}{state.fingerprint&&<p className="break-all text-sm">Review fingerprint: {state.fingerprint}</p>}
 </section>;
}
