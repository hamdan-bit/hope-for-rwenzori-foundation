import "server-only";
import { createClient } from "@supabase/supabase-js";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { cache } from "react";
import type { StaffSession,Staff } from "@/lib/access";
const prod=process.env.NODE_ENV==="production";
const accessName=prod?"__Host-hfrf-access":"hfrf-access";
const refreshName=prod?"__Host-hfrf-refresh":"hfrf-refresh";
const defaultUrl="https://svcyongnjgfzvgygsuhv.supabase.co";
export function authClient(){
 const url=process.env.HFRF_SUPABASE_URL||defaultUrl;const key=process.env.HFRF_SUPABASE_PUBLISHABLE_KEY;
 if(!key||!key.startsWith("sb_publishable_"))throw Error("Auth unavailable");
 if(url.replace(/\/$/,"")!==defaultUrl)throw Error("Wrong Auth project");
 return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false},global:{fetch:(input,init)=>fetch(input,{...init,redirect:"error",cache:"no-store",signal:AbortSignal.timeout(10000)})}});
}
export async function readTokens(){
 const c=await cookies();return {access_token:c.get(accessName)?.value||"",refresh_token:c.get(refreshName)?.value||""};
}
export async function setTokens(session:{access_token:string;refresh_token:string;expires_in?:number;expires_at?:number}){
 if(!session.access_token||!session.refresh_token)throw Error("Invalid session");
 // Deliberately bounded session: no background refresh or tokens in JS storage.
 // Require fresh password sign-in when cookies expire.
 const seconds=Math.max(0,Math.min(3600,session.expires_at?Math.floor(session.expires_at-Date.now()/1000):session.expires_in??3600));
 if(seconds<1)throw Error("Expired session");
 const c=await cookies(),opts={httpOnly:true,secure:prod,sameSite:"strict" as const,path:"/",maxAge:seconds};
 c.set(accessName,session.access_token,opts);c.set(refreshName,session.refresh_token,opts);
}
export async function clearTokens(){
 const c=await cookies(),opts={httpOnly:true,secure:prod,sameSite:"strict" as const,path:"/",maxAge:0};
 c.set(accessName,"",opts);c.set(refreshName,"",opts);
}
export async function inspectToken(token:string):Promise<StaffSession>{
 if(!token||token.length>8192||!/^[-\w]+\.[-\w]+\.[-\w]+$/.test(token))return {status:"signed_out"};
 try{
  const base=(process.env.HFRF_API_BASE_URL||defaultUrl+"/functions/v1/hfrf-service").replace(/\/$/,"");
  if(base!==defaultUrl+"/functions/v1/hfrf-service")return {status:"unavailable"};
  const r=await fetch(base+"/session",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:"{}",redirect:"error",cache:"no-store",signal:AbortSignal.timeout(10000)});
  if(r.status===401)return {status:"signed_out"};if(r.status===403)return {status:"denied"};if(!r.ok)return {status:"unavailable"};
  const j=await r.json();const d=j.data;if(j.version!==1||!d)return {status:"unavailable"};
  if(d.status==="mfa_required")return {status:"mfa_required"};
  if(d.status!=="ready"||typeof d.display_name!=="string"||!Array.isArray(d.roles)||!Array.isArray(d.permissions)||!d.permissions.length||!d.permissions.every((p:unknown)=>typeof p==="object"&&p!==null&&"code" in p&&typeof p.code==="string"&&"scope_id" in p&&(p.scope_id===null||typeof p.scope_id==="string")))return {status:"unavailable"};
  return d as Staff;
 }catch{return {status:"unavailable"};}
}
export const staffSession=cache(async()=>inspectToken((await readTokens()).access_token));
export async function requireStaff():Promise<Staff>{
 const s=await staffSession();
 if(s.status==="ready")return s;
 if(s.status==="mfa_required")redirect("/staff/mfa");
 redirect("/staff/login");
}
// MFA actions need the refresh token for SDK session hydration. Never do this in
// a GET/render. Verify live staff eligibility before using either token.
export async function mfaClient(){
 const tokens=await readTokens();if((await inspectToken(tokens.access_token)).status!=="mfa_required"||!tokens.refresh_token)throw Error("Sign in required");
 const client=authClient();const {data,error}=await client.auth.setSession(tokens);
 if(error||!data.session||(await inspectToken(data.session.access_token)).status!=="mfa_required")throw Error("Sign in required");
 await setTokens(data.session);
 return client;
}
