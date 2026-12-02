// F013.1.2B candidate. Server-side only; not imported by the deployed gateway.
// Database claim/finish must be transactional and scoped to a verified AAL2 actor.
// An ambiguous provider outcome must remain fenced for reconciliation. No retry.
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const emailPattern=/^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const validId=v=>typeof v==='string'&&uuid.test(v);
const validEmail=v=>typeof v==='string'&&v.length<=254&&v===v.trim().toLowerCase()&&emailPattern.test(v);
function randomPassword(){
 const bytes=crypto.getRandomValues(new Uint8Array(32));
 return 'Hfrf-!'+Array.from(bytes,b=>b.toString(16).padStart(2,'0')).join('');
}
// Contract: claim(requestId) validates current authorization, reviewer eligibility,
// fingerprint, collision and exactly-once reservation in the DB; returns a fresh
// correlation UUID and approved normalized email, or null. finish performs a CAS
// on the claimed execution, not on caller-provided identity or mutable metadata.
export async function executeProvisioning({requestId,claim,createUser,finish}){
 if(!validId(requestId))return {status:'denied'};
 let row;
 try{row=await claim(requestId);}catch{return {status:'unavailable'};}
 if(!row)return {status:'denied'};
 if(row.requestId!==requestId||!validId(row.correlationId)||!validEmail(row.email))return {status:'uncertain'};
 let result;
 try{
  result=await createUser({email:row.email,password:randomPassword(),email_confirm:false,app_metadata:{hfrf_provisioning_id:row.correlationId}});
 }catch{result=null;}
 const u=result?.data?.user;
 const matched=!result?.error&&validId(u?.id)&&u.email===row.email&&u.app_metadata?.hfrf_provisioning_id===row.correlationId&&!u.email_confirmed_at&&u.is_anonymous===false;
 const outcome=matched?{state:'created',authUserId:u.id}:{state:'uncertain',authUserId:null};
 try{
  const recorded=await finish({requestId,correlationId:row.correlationId,...outcome});
  if(recorded!==true)return {status:'uncertain'};
 }catch{return {status:'uncertain'};}
 return {status:outcome.state};
}
// Random bearer material is passed only to the verified recipient over a future
// supervised enrollment channel. Never use in an administrator password form.
export async function activationMaterial(){
 const token=Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,'0')).join('');
 return {token,digest:await activationDigest(token)};
}
export async function activationDigest(token){
 if(typeof token!=='string'||!/^[a-f0-9]{64}$/.test(token))throw new Error('Invalid activation material');
 const hash=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(token));
 return Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,'0')).join('');
}
