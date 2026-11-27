import "server-only";
import {cookies} from "next/headers";
import {cache} from "react";
import {redirect} from "next/navigation";
import {authClient} from "@/lib/staff-auth";
import {publicRead} from "@/lib/gateway";
import type {DonorSession} from "@/lib/donor-model";
const prod=process.env.NODE_ENV==="production",accessName=prod?"__Host-hfrf-donor-access":"hfrf-donor-access",refreshName=prod?"__Host-hfrf-donor-refresh":"hfrf-donor-refresh";
const base="https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service";
export async function donorTokens(){const c=await cookies();return {access_token:c.get(accessName)?.value||"",refresh_token:c.get(refreshName)?.value||""};}
export async function setDonorTokens(s:{access_token:string;refresh_token:string;expires_at?:number;expires_in?:number}){const age=Math.min(3600,s.expires_at?Math.floor(s.expires_at-Date.now()/1000):s.expires_in??3600);if(age<1||!s.access_token||!s.refresh_token)throw Error("Invalid session");const c=await cookies(),opts={httpOnly:true,secure:prod,sameSite:"strict" as const,path:"/",maxAge:age};c.set(accessName,s.access_token,opts);c.set(refreshName,s.refresh_token,opts);}
export async function clearDonorTokens(){const c=await cookies(),opts={httpOnly:true,secure:prod,sameSite:"strict" as const,path:"/",maxAge:0};c.set(accessName,"",opts);c.set(refreshName,"",opts);}
async function request<T>(token:string,action:string,args:Record<string,unknown>){if(!/^[-\w]+\.[-\w]+\.[-\w]+$/.test(token)||token.length>8192)return {status:401,data:null};try{const r=await fetch(base+"/donor",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify({action,args}),redirect:"error",cache:"no-store",signal:AbortSignal.timeout(10000)});if(!r.ok)return {status:r.status,data:null};const j=await r.json();return j.version===1?{status:200,data:j.data as T}:{status:503,data:null};}catch{return {status:503,data:null};}}
export async function inspectDonor(token:string):Promise<DonorSession>{const r=await request<DonorSession>(token,"session",{});if(r.status===401)return {status:"signed_out"};if(r.status===403)return {status:"denied"};if(r.data&&["ready","registration_required","link_required","mfa_required"].includes(r.data.status))return r.data;return {status:"unavailable"};}
export const donorSession=cache(async()=>inspectDonor((await donorTokens()).access_token));
export const donorPath=(s:DonorSession)=>s.status==="ready"?"/donor":s.status==="mfa_required"?"/donor/mfa":s.status==="registration_required"?"/donor/register":s.status==="link_required"?"/donor/link":"/donor/login";
export async function requireDonor(){const s=await donorSession();if(s.status!=="ready")redirect(donorPath(s));return s;}
export async function donorRequest<T>(action:string,args:Record<string,unknown>={}){return (await request<T>((await donorTokens()).access_token,action,args)).data;}
export async function donorMfaClient(){const tokens=await donorTokens();if((await inspectDonor(tokens.access_token)).status!=="mfa_required"||!tokens.refresh_token)throw Error("Sign in required");const c=authClient();const s=await c.auth.setSession(tokens);if(s.error||!s.data.session||(await inspectDonor(s.data.session.access_token)).status!=="mfa_required")throw Error("Sign in required");await setDonorTokens(s.data.session);return c;}
export async function signupConfig(){const r=await publicRead<{enabled:boolean}>("donor_registration");const siteKey=process.env.HFRF_DONOR_CAPTCHA_SITE_KEY??"",redirectTo=process.env.HFRF_DONOR_CONFIRM_REDIRECT??"";let valid=false;try{const u=new URL(redirectTo);valid=u.protocol==="https:"&&u.pathname==="/donor/login"&&!u.search&&!u.hash&&!u.username&&!u.password&&u.hostname.endsWith(".vercel.app");}catch{}return {enabled:process.env.HFRF_DONOR_SIGNUP_ENABLED==="true"&&r.status==="ok"&&r.data.enabled===true&&!!siteKey&&valid,siteKey,redirectTo};}
