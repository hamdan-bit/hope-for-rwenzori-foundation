import "server-only";
import {cache} from "react";
const DEFAULT_BASE="https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service";
const configured=process.env.HFRF_API_BASE_URL||DEFAULT_BASE;
const base=configured.replace(/\/$/,"");
export type Resource="donor_registration"|"intake_status"|"programmes"|"projects"|"site_settings"|"page"|"pages"|"article"|"articles"|"story"|"stories"|"navigation"|"campaign"|"campaigns"|"slides"|"impact"|"reports"|"partners";
export type Result<T>={status:"ok";data:T}|{status:"missing"}|{status:"unavailable"};
export type Block={kind:string;position:number;heading?:string;body?:string;link_label?:string;link_url?:string;publication_id?:string;alt_text?:string};
export type Content={kind:string;slug:string;route:string;title:string;summary?:string;seo_title?:string;seo_description?:string;blocks?:Block[]};
export type Campaign={slug:string;title:string;summary?:string;description?:string[];cover_publication_id?:string;target_minor?:number|string;raised_minor?:number|string;currency?:string;donations_enabled?:boolean;minor_unit?:number;progress_available?:boolean;updates?:Content[]};
export type Slide={headline:string;description?:string;desktop_publication_id:string;mobile_publication_id?:string;cta_label?:string;cta_destination?:string};
export type Impact={indicator:string;value_lower_bound:number|string;starts_on:string;ends_on:string;methodology:string};
export type Report={title:string;report_type:string;publication_id:string;published_at:string};
export type Partner={name:string;website?:string;logo_publication_id?:string};
async function read<T>(resource:Resource,key?:string,after?:string,limit=20):Promise<Result<T>> {
 try {
  const u=new URL(base+"/public");
  if(u.protocol!=="https:"&&u.hostname!=="localhost"&&u.hostname!=="127.0.0.1") return {status:"unavailable"};
  u.searchParams.set("resource",resource);if(key)u.searchParams.set("key",key);if(after)u.searchParams.set("after",after);u.searchParams.set("limit",String(limit));
  const response=await fetch(u,{cache:"no-store",signal:AbortSignal.timeout(5000),headers:{Accept:"application/json"}});
  if(response.status===404)return {status:"missing"};
  if(!response.ok)return {status:"unavailable"};
  const payload:unknown=await response.json();
  if(!payload||typeof payload!=="object"||!("version" in payload)||payload.version!==1||!("data" in payload))return {status:"unavailable"};
  if(payload.data===null)return {status:"missing"};
  return {status:"ok",data:payload.data as T};
 }catch{return {status:"unavailable"};}
}
export const publicRead=cache(read) as typeof read;
export function list<T>(result:Result<T[]>):T[]{return result.status==="ok"&&Array.isArray(result.data)?result.data:[];}
export async function gatewayHealth():Promise<"available"|"unavailable"> {
 try{const r=await fetch(base+"/health",{cache:"no-store",signal:AbortSignal.timeout(5000)});const j=await r.json();return r.ok&&j.version===1&&j.status==="ok"?"available":"unavailable";}catch{return "unavailable";}
}
export function mediaUrl(id?:string):string|undefined {
 return id&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)?DEFAULT_BASE+"/media/"+id.toLowerCase():undefined;
}
// Future authenticated workspace: only call from server with a verified user's
// access token. Never substitute a service-role key, never accept caller-supplied claims.
export async function adminRequest(accessToken:string,action:string,args:Record<string,unknown>):Promise<Result<unknown>>{
 if(!/^[-\w]+\.[-\w]+\.[-\w]+$/.test(accessToken))return {status:"unavailable"};
 try{if(new URL(base).origin!==new URL(DEFAULT_BASE).origin)return {status:"unavailable"};const response=await fetch(base+"/admin",{method:"POST",redirect:"error",cache:"no-store",headers:{Authorization:"Bearer "+accessToken,"Content-Type":"application/json"},body:JSON.stringify({action,args}),signal:AbortSignal.timeout(8000)});if(!response.ok)return {status:"unavailable"};const data=await response.json();return data.version===1?{status:"ok",data:data.data}:{status:"unavailable"};}catch{return {status:"unavailable"};}
}
