"use server";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {uuid} from "@/lib/cms-model";
import {revalidatePath} from "next/cache";
export type State={error?:string;message?:string};
const value=(f:FormData,k:string)=>String(f.get(k)??"").trim();
export async function donorLinkAction(_:State,f:FormData):Promise<State>{const staff=await requireStaff(),a=value(f,"action"),id=value(f,"id"),bad={error:"Link operation unavailable. Check verified identity, permission and current review material."};if(!uuid.test(id)||value(f,"verified")!=="yes")return bad;let args:Record<string,unknown>={id,verified:true};if(a==="f010_link_propose"&&hasPermission(staff,"fundraising.link_request")){const u=value(f,"user_id");if(!uuid.test(u))return bad;args.user_id=u;}else if(a==="f010_link_decide"&&hasPermission(staff,"fundraising.link_review")){const fp=value(f,"fingerprint"),decision=value(f,"decision");if(!/^[a-f0-9]{64}$/.test(fp)||!["approved","rejected"].includes(decision))return bad;Object.assign(args,{fingerprint:fp,decision});}else return bad;const res=await cmsRequest<{id:string}>(a,args);if(!res?.id)return bad;revalidatePath("/admin/donor-links");return {message:"Link workflow updated."};}
