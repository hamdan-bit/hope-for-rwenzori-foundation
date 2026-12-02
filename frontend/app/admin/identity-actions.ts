"use server";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {uuid} from "@/lib/cms-model";
import {revalidatePath} from "next/cache";
export type IdentityState={error?:string;message?:string};
const value=(f:FormData,k:string)=>String(f.get(k)??"").trim();
export async function identityAction(_:IdentityState,f:FormData):Promise<IdentityState>{
 const staff=await requireStaff(),a=value(f,"action");
 const bad={error:"Request unavailable. Check identity, approved scope, current state and independent review."};
 if(value(f,"verified")!=="yes")return bad;
 let args:Record<string,unknown>={verified:true};
 if(a==="f013_propose"&&hasPermission(staff,"iam.staff_request")){
  const target=value(f,"target_user"),op=value(f,"operation"),role=value(f,"role"),scope=value(f,"scope_id"),name=value(f,"display_name"),ref=value(f,"approval_ref");
  if(!uuid.test(target)||!["onboard","grant","revoke","suspend","reactivate","revoke_sessions"].includes(op)||! /^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$/.test(ref))return bad;
  const needsRole=["onboard","grant","revoke"].includes(op);
  if(needsRole?!/^staff_[a-z0-9_]{1,73}$/.test(role):!!role||!!scope)return bad;
  if(scope&&!uuid.test(scope))return bad;
  if(op==="onboard"?!name||name.length>120:!!name)return bad;
  Object.assign(args,{target_user:target,operation:op,role:role||null,scope_id:scope||null,display_name:name||null,approval_ref:ref});
 }else if(a==="f013_decide"&&hasPermission(staff,"iam.staff_review")){
  const id=value(f,"id"),fingerprint=value(f,"fingerprint"),decision=value(f,"decision");
  if(!uuid.test(id)||!/^[a-f0-9]{64}$/.test(fingerprint)||!["approved","rejected"].includes(decision))return bad;
  Object.assign(args,{id,fingerprint,decision});
 }else return bad;
 const r=await cmsRequest<{id:string}>(a,args);if(!r?.id)return bad;
 revalidatePath("/admin/users");return {message:a==="f013_propose"?"Request recorded for independent review.":"Review decision recorded."};
}
