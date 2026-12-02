import {executeProvisioning,establishProvisionedPassword,resetProvisionedPassword} from "./provisioning-core.mjs";
// HFRF development service gateway. No third-party imports or client secrets.
// GET is public; POST /admin verifies a real Auth user and the DB rechecks MFA/session/permission.
const base = Deno.env.get("SUPABASE_URL")?.replace(/\/$/, "") ?? "";
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const adminOrigins = new Set((Deno.env.get("HFRF_ADMIN_ORIGINS") ?? "").split(",").map(s => s.trim()).filter(Boolean));
const resources = new Set(["donor_registration","intake_status","programmes","projects","site_settings","page","pages","article","articles","story","stories","navigation","campaign","campaigns","slides","impact","reports","partners"]);
const actions = new Set(["f0132b_activate","f0132b_revoke_token","f0132b_recovery_propose","f0132b_recovery_decide","f0132_list","f0132_propose","f0132_decide","f013_list","f013_propose","f013_decide","f010_link_list","f010_link_propose","f010_link_decide","f008_read","f008_target","f008_observation","f008_observation_decide","f008_indicator","f008_period","f008_close_period","f008_snapshot","f008_withdraw_snapshot","f008_claim_enquiry","f008_enquiry_status","f008_template","f008_template_approve","f008_template_retire","f008_recover","f008_cancel_job","f008_delay_job","f007_read","f007_programme","f007_project","f007_community","f007_link_community","f007_programme_status","f007_project_status","f007_activity","f007_activity_status","f007_milestone","f007_intake","f007_enrol","f007_close_enrolment","f007_scholarship","f007_scholarship_decide","f007_guardian","f007_revoke_guardian","f007_department","f007_position","f007_staff","f007_volunteer_assign","f007_partner","f007_grant","f007_grant_requirement","f007_grant_allocation","f007_grant_transition","f006_read","f006_create_donor","f006_record_offline","f006_post_payment","f006_post_refund","f006_new_budget","f006_approve_budget","f006_new_expense","f006_new_reconciliation","f006_match_line","f005_save_slide","f005_media_picker","f005_media_catalogue","f005_media_metadata","f005_category","f005_campaign_catalogue","f005_new_campaign","f005_new_version","f005_save_version","f005_new_slide","f005_order_slides","f005_approve_version","f005_approve_slide","f005_activate_campaign","f005_release_material","cms_catalogue","cms_inspect_approved","new_draft","draft_detail","review_detail","save_draft","submit_draft","review_draft","restore_version","publish_content","withdraw_content","review_material","review_release","withdraw_review","withdraw_slide","partner_opt_in","partner_opt_out","withdraw_consent","approve_volunteer","publish_impact","approve_expense","record_assistance","my_notifications","mark_notification_read"]);
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const formats = new Map([["image/jpeg","jpg"],["image/png","png"],["image/webp","webp"],["video/mp4","mp4"],["application/pdf","pdf"]]);
class HttpError extends Error { constructor(public status: number, message: string) { super(message); } }
function headers(origin: string | null, admin = false): Headers {
  const h = new Headers({"Cache-Control":"no-store, private, max-age=0","Pragma":"no-cache","X-Content-Type-Options":"nosniff","Referrer-Policy":"no-referrer","X-Robots-Tag":"noindex, nofollow","Content-Security-Policy":"default-src 'none'; sandbox"});
  if (!admin) h.set("Access-Control-Allow-Origin","*");
  else if (origin && adminOrigins.has(origin)) { h.set("Access-Control-Allow-Origin",origin); h.set("Vary","Origin"); }
  return h;
}
function json(value: unknown, status: number, h: Headers): Response {
  h.set("Content-Type","application/json; charset=utf-8");
  return new Response(JSON.stringify(value),{status,headers:h});
}
function configured() { if (!base || !service || !anon) throw new HttpError(503,"Service unavailable"); }
async function rpc(action: string, args: Record<string,unknown>, claims: Record<string,unknown>|null = null): Promise<any> {
  configured();
  const body = JSON.stringify({p_action:action,p_args:args,p_claims:claims});
  const common = {"apikey":service,"Authorization":"Bearer "+service,"Content-Type":"application/json"};
  let res = await fetch(base+"/rest/v1/rpc/hfrf_service_gateway",{method:"POST",headers:common,body,signal:AbortSignal.timeout(8000)});
  if (!res.ok) {
    const err = await res.json().catch(()=>({}));
    // Hosted projects may expose public or api; local config exposes only api.
    // Retry only on schema/function-not-found errors, never after a mutation error.
    if (err.code==="PGRST106" || err.code==="PGRST202") {
      res = await fetch(base+"/rest/v1/rpc/service_gateway",{method:"POST",headers:{...common,"Content-Profile":"api"},body,signal:AbortSignal.timeout(8000)});
    } else {
      throw new HttpError(err.code==="42501"?403:err.code==="22023"||err.code==="22P02"?400:err.code==="23514"||err.code==="23505"||err.code==="23503"||err.code==="23502"?409:503,err.code==="42501"?"Access denied":"Operation unavailable");
    }
  }
  if (!res.ok) {
    const err = await res.json().catch(()=>({}));
    throw new HttpError(err.code==="42501"?403:err.code==="22023"||err.code==="22P02"?400:err.code==="23514"||err.code==="23505"||err.code==="23503"||err.code==="23502"?409:503,err.code==="42501"?"Access denied":"Operation unavailable");
  }
  return await res.json();
}
async function verifiedClaims(req: Request, requireMfa = true): Promise<Record<string,unknown>> {
  configured();
  const auth = req.headers.get("Authorization") ?? "";
  if (!/^Bearer [A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(auth) || auth.length>8192) throw new HttpError(401,"Authentication required");
  // The Auth server verifies the signature and token. Decode claims only after
  // successful verification, and bind them to the returned user identity.
  const res = await fetch(base+"/auth/v1/user",{headers:{apikey:anon,Authorization:auth},signal:AbortSignal.timeout(8000)});
  if (!res.ok) throw new HttpError(401,"Authentication required");
  const user = await res.json();
  let c: any;
  try {
    const part=auth.slice(7).split(".")[1].replace(/-/g,"+").replace(/_/g,"/");
    c=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(part.padEnd(Math.ceil(part.length/4)*4,"=")),x=>x.charCodeAt(0))));
  } catch { throw new HttpError(401,"Authentication required"); }
  if (!uuid.test(user.id ?? "") || c.sub!==user.id || c.role!=="authenticated" || c.is_anonymous===true || user.is_anonymous===true || !uuid.test(c.session_id??"") || typeof c.exp!=="number" || c.exp<=Date.now()/1000) throw new HttpError(401,"Authentication required");
  if (!["aal1","aal2"].includes(c.aal) || (requireMfa && c.aal!=="aal2")) throw new HttpError(403,"Multi-factor authentication required");
  return {sub:user.id,session_id:c.session_id,role:"authenticated",aal:c.aal,is_anonymous:false};
}
async function boundedBody(req: Request): Promise<any> {
  const max=128*1024;
  if (!req.headers.get("Content-Type")?.toLowerCase().startsWith("application/json")) throw new HttpError(415,"JSON required");
  if (Number(req.headers.get("Content-Length")??0)>max) throw new HttpError(413,"Request too large");
  const reader=req.body?.getReader();
  if (!reader) throw new HttpError(400,"Invalid request");
  const parts: Uint8Array[]=[]; let size=0;
  try { while (true) { const chunk=await reader.read(); if(chunk.done) break; size+=chunk.value.byteLength; if(size>max){await reader.cancel();throw new HttpError(413,"Request too large");} parts.push(chunk.value); } } finally { reader.releaseLock(); }
  const all=new Uint8Array(size); let offset=0; for(const part of parts){all.set(part,offset);offset+=part.byteLength;}
  try { return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(all)); } catch { throw new HttpError(400,"Invalid JSON"); }
}
async function deliver(id: string,h: Headers,claims:Record<string,unknown>|null=null): Promise<Response> {
  if (!uuid.test(id)) throw new HttpError(404,"Not found");
  const read=()=>claims?rpc("admin",{action:"f005_preview_media",args:{id}},claims):rpc("media",{id});
  const d=await read();
  if (!d) throw new HttpError(404,"Not found");
  const ext=formats.get(d.mime_type);
  if (!ext || d.object_key!==id.toLowerCase()+"/delivery."+ext || !Number.isSafeInteger(d.size_bytes) || d.size_bytes<1 || d.size_bytes>52428800 || !/^[0-9a-f]{64}$/.test(d.sha256)) throw new HttpError(404,"Not found");
  const key=d.object_key.split("/").map(encodeURIComponent).join("/");
  const res=await fetch(base+"/storage/v1/object/authenticated/hfrf-media-delivery/"+key,{headers:{apikey:service,Authorization:"Bearer "+service},signal:AbortSignal.timeout(20000)});
  if(!res.ok || !res.body) throw new HttpError(404,"Not found");
  // Read at most the approved byte count; verify integrity before serving.
  const bytes=new Uint8Array(d.size_bytes);let offset=0;const reader=res.body.getReader();
  try { while(true){const c=await reader.read();if(c.done)break;if(offset+c.value.byteLength>bytes.length){await reader.cancel();throw new HttpError(404,"Not found");}bytes.set(c.value,offset);offset+=c.value.byteLength;} } finally {reader.releaseLock();}
  if(offset!==bytes.length)throw new HttpError(404,"Not found");
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),b=>b.toString(16).padStart(2,"0")).join("");
  if(digest!==d.sha256)throw new HttpError(404,"Not found");
  // Recheck rights after download. Previously delivered bytes cannot be recalled.
  const current=await read();
  if(!current || current.object_key!==d.object_key || current.sha256!==d.sha256 || current.mime_type!==d.mime_type || current.size_bytes!==d.size_bytes)throw new HttpError(404,"Not found");
  h.set("Content-Type",d.mime_type);h.set("Content-Length",String(bytes.length));h.set("Content-Disposition",(ext==="pdf"?"attachment":"inline")+'; filename="publication.'+ext+'"');
  return new Response(bytes,{headers:h,status:200});
}
async function upload(req:Request,claims:Record<string,unknown>,h:Headers):Promise<Response>{
 const max=3145728;const mime=req.headers.get("Content-Type")??"";
 if(!["image/png","image/jpeg","image/webp"].includes(mime)||Number(req.headers.get("Content-Length")??0)>max)throw new HttpError(415,"Only JPEG, PNG or WebP up to 3 MiB");
 const title=decodeURIComponent(req.headers.get("X-HFRF-Title")??"").trim(),alt=decodeURIComponent(req.headers.get("X-HFRF-Alt")??"").trim();
 if(!title||title.length>250||alt.length>500)throw new HttpError(400,"Invalid metadata");
 const reader=req.body?.getReader();if(!reader)throw new HttpError(400,"Missing file");
 let n=0;const chunks:Uint8Array[]=[];try{while(true){const c=await reader.read();if(c.done)break;n+=c.value.length;if(n>max){await reader.cancel();throw new HttpError(413,"File too large");}chunks.push(c.value);}}finally{reader.releaseLock();}
 const bytes=new Uint8Array(n);let offset=0;for(const c of chunks){bytes.set(c,offset);offset+=c.length;}
 const ascii=(start:number,end:number)=>String.fromCharCode(...bytes.slice(start,end));
 const match=mime==="image/png"?n>=24&&[137,80,78,71,13,10,26,10].every((b,i)=>bytes[i]===b)&&ascii(12,16)==="IHDR":mime==="image/jpeg"?n>=4&&bytes[0]===255&&bytes[1]===216&&bytes[2]===255&&bytes[n-2]===255&&bytes[n-1]===217:n>=16&&ascii(0,4)==="RIFF"&&ascii(8,12)==="WEBP";
 if(!match)throw new HttpError(415,"File signature mismatch");
 // Registration rechecks live MFA and ownership; pending rows are never deliverable.
 const d=await rpc("admin",{action:"f005_register_upload",args:{mime_type:mime,size_bytes:n,title,alt_text:alt}},claims);
 if(!uuid.test(d?.id??"")||d.object_key!==d.id+"/original."+formats.get(mime))throw new HttpError(503,"Registration failed");
 const key=d.object_key.split("/").map(encodeURIComponent).join("/");
 const res=await fetch(base+"/storage/v1/object/hfrf-media-originals/"+key,{method:"POST",headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":mime,"x-upsert":"false"},body:bytes,signal:AbortSignal.timeout(20000)});
 if(!res.ok)throw new HttpError(503,"Storage upload failed; pending registration retained for reconciliation");
 return json({version:1,data:{id:d.id,status:"pending_scan"}},201,h);
}

const credentialPaths=new Set(["/provisioning/execute","/provisioning/issue","/provisioning/password"]);
const credentialEnabled=()=>Deno.env.get("HFRF_PROVISIONING_CREDENTIALS_ENABLED")==="true";
function exactFields(b:any,fields:string[]):boolean{
 return !!b&&typeof b==="object"&&!Array.isArray(b)&&Object.keys(b).length===fields.length&&fields.every(k=>Object.hasOwn(b,k));
}
async function providerMutation(method:"POST"|"PUT",id:string|null,attrs:Record<string,unknown>){
 configured();
 if(id!==null&&!uuid.test(id))return {error:true};
 // GoTrue admin API is server-only. No password, token or response logging.
 const res=await fetch(base+"/auth/v1/admin/users"+(id?"/"+id:""),{method,headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"},body:JSON.stringify(attrs),redirect:"error",signal:AbortSignal.timeout(8000)});
 if(!res.ok){await res.body?.cancel();return {error:true};}
 const u=await res.json();
 return {data:{user:u?.user??u},error:null};
}
async function credentialRequest(req:Request,path:string,h:Headers,origin:string|null):Promise<Response>{
 if(!credentialEnabled())throw new HttpError(503,"Credential workflow unavailable");
 if(req.method!=="POST")throw new HttpError(405,"Method not allowed");
 if(origin&&!adminOrigins.has(origin))throw new HttpError(403,"Access denied");
 const b=await boundedBody(req);
 if(typeof b?.request_id!=="string"||!uuid.test(b.request_id)||b.request_id!==b.request_id.toLowerCase())throw new HttpError(400,"Invalid request");
 const requestId=b.request_id;
 const call=(action:string,args:Record<string,unknown>,claims:Record<string,unknown>|null=null)=>rpc("provisioning_provider",{action,args},claims);
 if(path==="/provisioning/execute"){
  if(!exactFields(b,["request_id"]))throw new HttpError(400,"Invalid request");
  const claims=await verifiedClaims(req,true);
  const result=await executeProvisioning({requestId,claim:()=>call("execute_claim",{request_id:requestId},claims),createUser:(attrs:Record<string,unknown>)=>providerMutation("POST",null,attrs),finish:(r:any)=>call("execute_finish",{request_id:requestId,correlation_id:r.correlationId,state:r.state,auth_user_id:r.authUserId},claims)});
  return json({version:1,data:result},200,h);
 }
 if(path==="/provisioning/issue"){
  if(!exactFields(b,["request_id","kind","digest","proof_ref"])||!["activation","recovery"].includes(b.kind)||typeof b.digest!=="string"||!/^[a-f0-9]{64}$/.test(b.digest)||typeof b.proof_ref!=="string"||!/^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$/.test(b.proof_ref))throw new HttpError(400,"Invalid request");
  const claims=await verifiedClaims(req,true);
  const issued=await call(b.kind+"_issue",{request_id:requestId,digest:b.digest,proof_ref:b.proof_ref},claims);
  return json({version:1,data:{issued:issued===true}},200,h);
 }
 // A server-to-server ingress secret (never in browser code) is additionally
 // required on the unauthenticated, single-use recipient credential endpoint.
 const secret=Deno.env.get("HFRF_PROVISIONING_PROXY_SECRET")??"",provided=req.headers.get("X-HFRF-Provisioning-Secret")??"";
 if(secret.length<32||provided.length!==secret.length)throw new HttpError(403,"Access denied");
 let diff=0;for(let i=0;i<secret.length;i++)diff|=secret.charCodeAt(i)^provided.charCodeAt(i);
 if(diff!==0)throw new HttpError(403,"Access denied");
 if(!exactFields(b,["request_id","kind","token","password"])||!["activation","recovery"].includes(b.kind)||typeof b.token!=="string"||!/^[a-f0-9]{64}$/.test(b.token)||typeof b.password!=="string"||b.password.length<15||new TextEncoder().encode(b.password).length>72)throw new HttpError(400,"Invalid request");
 const fn=b.kind==="activation"?establishProvisionedPassword:resetProvisionedPassword;
 const result=await fn({requestId,token:b.token,password:b.password,claim:(r:any)=>call(b.kind+"_claim",{request_id:requestId,digest:r.digest}),updateUser:(id:string,attrs:Record<string,unknown>)=>providerMutation("PUT",id,attrs),finish:(r:any)=>call(b.kind+"_finish",{request_id:requestId,correlation_id:r.correlationId,state:r.state})});
 // A generic response avoids leaking identity, token validity or provider detail.
 const completed=result.status==="password_established"||result.status==="password_reset";
 return json({version:1,data:{completed}},200,h);
}

Deno.serve(async req=>{
  const url=new URL(req.url);
  const path=url.pathname.replace(/^\/functions\/v1\/hfrf-service(?=\/|$)/,"").replace(/^\/hfrf-service(?=\/|$)/,"");
  const origin=req.headers.get("Origin");const admin=credentialPaths.has(path)||path==="/provisioning/bind"||path==="/donor"||path==="/admin"||path==="/session"||path==="/dashboard"||path==="/upload"||path.startsWith("/preview-media/");const h=headers(origin,admin);
  try {
    if(req.method==="OPTIONS"){
      if(admin&&origin&&!adminOrigins.has(origin))throw new HttpError(403,"Access denied");
      h.set("Access-Control-Allow-Methods",admin?"POST, OPTIONS":"GET, OPTIONS");h.set("Access-Control-Allow-Headers",admin?"authorization, apikey, content-type":"apikey, authorization, content-type");
      return new Response(null,{status:204,headers:h});
    }
    // Recipient binding deliberately bypasses staff-profile lookup, never Auth
    // verification. The DB checks the live recipient's verified TOTP session.
    // This route accepts no passwords, tokens, role IDs or caller-supplied claims.
    if(credentialPaths.has(path))return await credentialRequest(req,path,h,origin);
    if(path==="/provisioning/bind"){
      if(req.method!=="POST")throw new HttpError(405,"Method not allowed");
      if(origin&&!adminOrigins.has(origin))throw new HttpError(403,"Access denied");
      const claims=await verifiedClaims(req,true);const b=await boundedBody(req);
      if(!b||typeof b!=="object"||Array.isArray(b)||Object.keys(b).length!==1||typeof b.request_id!=="string"||!uuid.test(b.request_id))throw new HttpError(400,"Invalid request");
      const data=await rpc("provisioning_bind",{request_id:b.request_id},claims);
      return json({version:1,data},200,h);
    }
    if(path==="/donor"){
      if(req.method!=="POST")throw new HttpError(405,"Method not allowed");
      if(origin&&!adminOrigins.has(origin))throw new HttpError(403,"Access denied");
      const claims=await verifiedClaims(req,false);const b=await boundedBody(req);
      if(!b||!["session","register","dashboard","profile","mark_read","receipt"].includes(b.action)||!b.args||typeof b.args!=="object"||Array.isArray(b.args))throw new HttpError(400,"Invalid request");
      const data=await rpc("donor",{action:b.action,args:b.args},claims);
      return json({version:1,data},200,h);
    }
    if(admin){
      if(req.method!=="POST")throw new HttpError(405,"Method not allowed");
      if(origin&&!adminOrigins.has(origin))throw new HttpError(403,"Access denied");
      const claims=await verifiedClaims(req,path!=="/session");
      const session=await rpc("staff_session",{},claims);
      if(path==="/session")return json({version:1,data:session},200,h);
      if(session?.status!=="ready")throw new HttpError(403,"Access denied");
      if(path.startsWith("/preview-media/"))return await deliver(path.slice(15),h,claims);
      if(path==="/upload")return await upload(req,claims,h);
      if(path==="/dashboard")return json({version:1,data:await rpc("dashboard",{},claims)},200,h);
      const b=await boundedBody(req);
      if(!b||typeof b!=="object"||Array.isArray(b)||!actions.has(b.action)||!b.args||typeof b.args!=="object"||Array.isArray(b.args))throw new HttpError(400,"Invalid request");
      const data=await rpc("admin",{action:b.action,args:b.args},claims);
      return json({version:1,data},200,h);
    }
    // Contact and subscription intake are deliberately not opened until abuse
    // controls and secure confirmation/unsubscribe delivery are configured.
    if(path==="/contact"||path==="/volunteer"){
      if(req.method!=="POST")throw new HttpError(405,"Method not allowed");
      // Only a configured trusted server that completed anti-abuse checks can invoke intake.
      const secret=Deno.env.get("HFRF_INTAKE_PROXY_SECRET")??"",provided=req.headers.get("X-HFRF-Intake-Secret")??"";
      if(secret.length<32||provided.length!==secret.length)throw new HttpError(503,"Intake unavailable");
      let diff=0;for(let i=0;i<secret.length;i++)diff|=secret.charCodeAt(i)^provided.charCodeAt(i);
      if(diff!==0)throw new HttpError(403,"Access denied");
      const b=await boundedBody(req);
      if(!b||typeof b!=="object"||!uuid.test(b.request_key??"")||b.consent!==true||typeof b.email!=="string"||b.email.length>320||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(b.email)||typeof b.name!=="string"||b.name.length<1||b.name.length>250)throw new HttpError(400,"Invalid request");
      const args:Record<string,unknown>={request_key:b.request_key,email:b.email,name:b.name,consent:true};
      if(path==="/contact"){
        if(!/^[a-f0-9]{64}$/.test(b.client_hash??"")||typeof b.subject!=="string"||b.subject.length<1||b.subject.length>250||typeof b.message!=="string"||b.message.length<1||b.message.length>5000)throw new HttpError(400,"Invalid request");
        Object.assign(args,{client_hash:b.client_hash,subject:b.subject,message:b.message});
      }else{
        const actor=Deno.env.get("HFRF_VOLUNTEER_INTAKE_ACTOR")??"";
        if(!uuid.test(actor))throw new HttpError(503,"Intake unavailable");
        if(typeof b.motivation!=="string"||b.motivation.length<1||b.motivation.length>5000||typeof b.phone!=="string"||b.phone.length>80)throw new HttpError(400,"Invalid request");
        Object.assign(args,{actor_id:actor,motivation:b.motivation,phone:b.phone});
      }
      const data=await rpc("intake",{action:path.slice(1),args});
      if(!uuid.test(data?.id??""))throw new HttpError(503,"Intake unavailable");
      return json({version:1,data:{accepted:true}},201,h);
    }
    if(path==="/subscribe"||path==="/confirm"||path==="/unsubscribe")throw new HttpError(503,"Subscription token delivery not enabled");
    if(req.method!=="GET")throw new HttpError(405,"Method not allowed");
    if(path==="/health") { const check=await rpc("read",{resource:"site_settings"});if(check?.version!==1)throw new HttpError(503,"Service unavailable");return json({version:1,status:"ok"},200,h); }
    if(path.startsWith("/media/"))return await deliver(path.slice(7),h);
    if(path!=="/public")throw new HttpError(404,"Not found");
    const resource=url.searchParams.get("resource")??"";if(!resources.has(resource))throw new HttpError(400,"Unknown resource");
    const key=url.searchParams.get("key");const after=url.searchParams.get("after");const limit=Number(url.searchParams.get("limit")??"20");
    if((key?.length??0)>240||(after?.length??0)>240||!Number.isInteger(limit)||limit<1||limit>50)throw new HttpError(400,"Invalid query");
    const data=await rpc("read",{resource,key,after,limit});
    if(data?.version!==1)throw new HttpError(503,"Service unavailable");
    return json(data,data.data===null?404:200,h);
  }catch(err){return json({error:err instanceof HttpError?err.message:"Service unavailable"},err instanceof HttpError?err.status:503,h);}
});
