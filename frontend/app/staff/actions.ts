"use server";
import { redirect } from "next/navigation";
import { authClient,clearTokens,inspectToken,mfaClient,readTokens,setTokens } from "@/lib/staff-auth";
export type ActionState={error?:string;secret?:string;factorId?:string;factors?:{id:string;name:string}[]};
const field=(data:FormData,name:string)=>typeof data.get(name)==="string"?String(data.get(name)):"";
const failure={error:"Sign-in or verification failed. Check your details or contact the foundation administrator."};
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export async function login(_:ActionState,data:FormData):Promise<ActionState>{
 const email=field(data,"email").trim(),password=field(data,"password");
 if(!email||email.length>254||!password||password.length>1024)return failure;
 let next="/staff/login";
 try{
  const c=authClient();const {data:auth,error}=await c.auth.signInWithPassword({email,password});
  if(error||!auth.session)return failure;
  const state=await inspectToken(auth.session.access_token);
  if(state.status!=="ready"&&state.status!=="mfa_required"){await c.auth.signOut({scope:"local"}).catch(()=>{});await clearTokens();return failure;}
  await setTokens(auth.session);next=state.status==="ready"?"/admin":"/staff/mfa";
 }catch{return failure;}
 redirect(next);
}
export async function loadFactors(_:ActionState,_data:FormData):Promise<ActionState>{
 try{
  const c=await mfaClient();const {data,error}=await c.auth.mfa.listFactors();
  if(error)return failure;
  const verified=data.totp.filter(f=>f.status==="verified").map(f=>({id:f.id,name:f.friendly_name||"Authenticator app"}));
  if(verified.length)return {factors:verified};
  // Do not permit replacing a verified factor through the setup flow.
  if(data.all.some(f=>f.status==="verified"))return {error:"This account uses another MFA method. Contact your administrator for supported TOTP setup."};
  // Remove abandoned unverified TOTP enrollments only, never verified factors.
  for(const f of data.all.filter(f=>f.factor_type==="totp"&&f.status==="unverified")){
   const removed=await c.auth.mfa.unenroll({factorId:f.id});if(removed.error)return failure;
  }
  const enrolled=await c.auth.mfa.enroll({factorType:"totp",friendlyName:"HFRF Authenticator"});
  if(enrolled.error||!enrolled.data.totp?.secret)return failure;
  return {factorId:enrolled.data.id,secret:enrolled.data.totp.secret};
 }catch{return failure;}
}
export async function verifyFactor(_:ActionState,data:FormData):Promise<ActionState>{
 const factorId=field(data,"factorId"),code=field(data,"code").trim();
 if(!uuid.test(factorId)||!/^\d{6}$/.test(code))return {error:"Enter a six-digit authenticator code."};
 try{
  const c=await mfaClient();const list=await c.auth.mfa.listFactors();
  if(list.error||!list.data.all.some(f=>f.id===factorId&&f.factor_type==="totp"))return failure;
  const result=await c.auth.mfa.challengeAndVerify({factorId,code});
  if(result.error||!result.data.access_token||!result.data.refresh_token)return {error:"Verification failed. Use the current code from your authenticator app."};
  if((await inspectToken(result.data.access_token)).status!=="ready"){await c.auth.signOut({scope:"local"}).catch(()=>{});await clearTokens();return failure;}
  await setTokens(result.data);
 }catch{return failure;}
 redirect("/admin");
}
export async function logout(){
 let confirmed=false;
 try{const tokens=await readTokens();if(tokens.access_token&&tokens.refresh_token){
  const c=authClient();const s=await c.auth.setSession(tokens);if(!s.error){const out=await c.auth.signOut({scope:"local"});confirmed=!out.error;}
 }}catch{}
 await clearTokens();
 redirect(confirmed?"/staff/login?logout=1":"/staff/login?logout=local");
}
