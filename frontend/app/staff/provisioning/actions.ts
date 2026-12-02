"use server";
import {readTokens,requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
const base="https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service";
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const hex=/^[0-9a-f]{64}$/;
const proof=/^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$/;
const tokenPattern=/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const enabled=()=>process.env.HFRF_PROVISIONING_CREDENTIALS_ENABLED==="true"&&(process.env.HFRF_API_BASE_URL||base).replace(/\/$/,"")===base;
async function post(path:string,body:Record<string,unknown>,headers:Record<string,string>){
 if(!enabled())return null;
 try{
  const r=await fetch(base+path,{method:"POST",headers:{"Content-Type":"application/json",...headers},body:JSON.stringify(body),redirect:"error",cache:"no-store",signal:AbortSignal.timeout(25000)});
  if(!r.ok)return null;const data=await r.json();return data.version===1?data.data:null;
 }catch{return null;}
}
export async function recipientPassword(requestId:string,kind:string,token:string,password:string):Promise<boolean>{
 if(!enabled()||typeof requestId!=="string"||!uuid.test(requestId)||!["activation","recovery"].includes(kind)||typeof token!=="string"||!hex.test(token)||typeof password!=="string"||password.length<15||new TextEncoder().encode(password).length>72)return false;
 const secret=process.env.HFRF_PROVISIONING_PROXY_SECRET||"";
 if(secret.length<32)return false;
 const r=await post("/provisioning/password",{request_id:requestId,kind,token,password},{"X-HFRF-Provisioning-Secret":secret});
 return r?.completed===true;
}
export async function recipientBind(requestId:string,token:string):Promise<boolean>{
 if(!enabled()||typeof requestId!=="string"||!uuid.test(requestId)||typeof token!=="string"||token.length>8192||!tokenPattern.test(token))return false;
 return (await post("/provisioning/bind",{request_id:requestId},{Authorization:"Bearer "+token}))?.bound===true;
}
export async function supervisedDecision(_: {message?:string;error?:string;reference?:string;fingerprint?:string},form:FormData):Promise<{message?:string;error?:string;reference?:string;fingerprint?:string}>{
 const bad={error:"Request unavailable. Check the approved identity, current state and independent verification."};
 if(!enabled()||form.get("verified")!=="yes")return bad;
 const s=await requireStaff(),action=String(form.get("action")||""),id=String(form.get("request_id")||""),digest=String(form.get("digest")||""),ref=String(form.get("proof_ref")||""),kind=String(form.get("kind")||""),fp=String(form.get("fingerprint")||"");
 if(!uuid.test(id))return bad;
 const requester=hasPermission(s,"iam.staff_request")&&s.roles.some(r=>r.code==="staff_super_admin"&&r.scope_id===null)&&s.roles.some(r=>r.code==="staff_platform_admin"&&r.scope_id===null);
 const reviewer=hasPermission(s,"iam.staff_review")&&!s.roles.some(r=>["staff_super_admin","staff_platform_admin"].includes(r.code));
 const {access_token}=await readTokens();const headers={Authorization:"Bearer "+access_token};
 if(action==="execute"&&requester){const r=await post("/provisioning/execute",{request_id:id},headers);return r?.status==="created"?{message:"Unconfirmed Auth identity created. No role granted."}:bad;}
 if(action==="issue"&&reviewer&&hex.test(digest)&&proof.test(ref)&&["activation","recovery"].includes(kind)){const r=await post("/provisioning/issue",{request_id:id,kind,digest,proof_ref:ref},headers);return r?.issued===true?{message:"Digest registered. Recipient may submit their private secret and password."}:bad;}
 if(action==="activate"&&reviewer){const r=await cmsRequest<{activated:boolean}>("f0132b_activate",{request_id:id});return r?.activated===true?{message:"Approved staff role activated. Recipient must sign in again."}:bad;}
 if(action==="recovery_propose"&&requester&&proof.test(ref)){const r=await cmsRequest<{id:string;fingerprint:string}>("f0132b_recovery_propose",{target_user:id,proof_ref:ref});return r&&uuid.test(r.id)&&hex.test(r.fingerprint)?{message:"Recovery request recorded; no password reset.",reference:r.id,fingerprint:r.fingerprint}:bad;}
 if(action==="recovery_review"&&reviewer&&hex.test(fp)){const decision=String(form.get("decision")||"");if(!["approved","rejected"].includes(decision))return bad;const r=await cmsRequest<{decided:boolean}>("f0132b_recovery_decide",{request_id:id,fingerprint:fp,decision});return r?.decided===true?{message:"Independent decision recorded. No password reset."}:bad;}
 return bad;
}
