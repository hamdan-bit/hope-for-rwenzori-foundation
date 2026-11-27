"use server";
import {revalidatePath} from "next/cache";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {forms,scopedCodes} from "@/lib/analytics-model";
import {uuid} from "@/lib/cms-model";

export type State={error?:string;message?:string};
const value=(f:FormData,k:string)=>typeof f.get(k)==="string"?String(f.get(k)).trim():"";
const fail={error:"Operation rejected or unavailable. Check assigned scope, current status, fields and required evidence."};
export async function analyticsAction(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff(),a=value(f,"action"),spec=forms.find(x=>x.action===a);
 if(!spec||!(scopedCodes.includes(spec.permission)?staff.permissions.some(p=>p.code===spec.permission&&p.scope_id!==null):hasPermission(staff,spec.permission)))return fail;
 const b:Record<string,unknown>={};
 if(spec.target){const id=value(f,"id");if(!uuid.test(id))return fail;b.id=id;}
 if(spec.confirm&&value(f,"confirmed")!=="yes")return fail;
 if(spec.fingerprint){const s=value(f,"fingerprint");if(!/^[a-f0-9]{64}$/.test(s))return fail;b.fingerprint=s;}
 for(const x of spec.fields){
  const v=value(f,x.key);if(!v){if(!x.optional)return fail;b[x.key]=null;continue;}
  if(v.length>(x.key==="body"?20000:4000))return fail;
  if(x.type==="choice"&&(x.key==="currency"?!/^[A-Z]{3}$/.test(v):!uuid.test(v)))return fail;
  if(x.type==="select"&&!x.options?.includes(v))return fail;
  if(x.type==="key"&&!/^[a-z][a-z0-9_]{0,79}$/.test(v))return fail;
  if(x.type==="numeric"&&!/^-?\d{1,16}(\.\d{1,8})?$/.test(v))return fail;
  if(x.type==="decimal"&&(!/^\d{1,12}(\.\d{1,6})?$/.test(v)||Number(v)<=0))return fail;
  if(x.type==="date"&&!/^\d{4}-\d{2}-\d{2}$/.test(v))return fail;
  if(x.type==="datetime-local"){if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(v)||!Number.isFinite(Date.parse(v+"Z")))return fail;b[x.key]=v+":00Z";continue;}
  if(x.type==="url"&&!v.startsWith("https://"))return fail;
  b[x.key]=v;
 }
 const result=await cmsRequest<{id?:string;recovered?:number}>(a,b);if(!result?.id&&typeof result?.recovered!=="number")return fail;
 revalidatePath("/admin","layout");return {message:typeof result?.recovered==="number"?`Recovered ${result.recovered} expired leases. No messages dispatched.`:"Saved. Review the refreshed records."};
}

export async function reviewImpact(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff(),id=value(f,"id"),fp=value(f,"fingerprint");
 if(!hasPermission(staff,"publishing.review")||!uuid.test(id)||!/^[a-f0-9]{64}$/.test(fp)||value(f,"confirmed")!=="yes")return fail;
 const result=await cmsRequest<{id:string}>("review_release",{id,kind:"impact",expected_fingerprint:fp});
 if(!result?.id)return fail;revalidatePath("/admin","layout");return {message:"Exact release reviewed. Public eligibility is rechecked on every read."};
}
export async function withdrawImpactReview(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff(),id=value(f,"id");if(!hasPermission(staff,"publishing.withdraw")||!uuid.test(id)||value(f,"confirmed")!=="yes")return fail;
 const result=await cmsRequest<{id:string}>("withdraw_review",{id});if(!result?.id)return fail;revalidatePath("/admin","layout");return {message:"Release review withdrawn."};
}
