"use server";
import {revalidatePath} from "next/cache";
import {requireStaff,readTokens} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {uuid} from "@/lib/cms-model";
export type State={message?:string;error?:string};
const fail={error:"Operation rejected or unavailable. Check permissions, approved media, finance settings and stale edits. Reload before retrying."};
const val=(f:FormData,k:string)=>typeof f.get(k)==="string"?String(f.get(k)).trim():"";
const nullable=(f:FormData,k:string)=>val(f,k)||null;
const date=(f:FormData,k:string)=>{const s=val(f,k);if(!s)return null;if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(s)||!Number.isFinite(Date.parse(s+"Z")))throw Error("Invalid time");return s+":00Z";};
const origin="https://svcyongnjgfzvgygsuhv.supabase.co";
export async function uploadImage(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff();if(!hasPermission(staff,"media.manage"))return fail;
 const file=f.get("file"),title=val(f,"title"),alt=val(f,"alt_text");
 if(!(file instanceof File)||!["image/jpeg","image/png","image/webp"].includes(file.type)||file.size<1||file.size>3145728||!title||title.length>250||alt.length>500)return {error:"Choose a JPEG, PNG or WebP up to 3 MiB and enter a title."};
 try{const {access_token}=await readTokens();const res=await fetch(origin+"/functions/v1/hfrf-service/upload",{method:"POST",redirect:"error",cache:"no-store",headers:{Authorization:"Bearer "+access_token,"Content-Type":file.type,"X-HFRF-Title":encodeURIComponent(title),"X-HFRF-Alt":encodeURIComponent(alt)},body:await file.arrayBuffer(),signal:AbortSignal.timeout(30000)});if(!res.ok)return {error:"Upload not confirmed. Check the library for a pending registration before retrying."};const j=await res.json();if(j.version!==1||j.data?.status!=="pending_scan")return fail;revalidatePath("/admin","layout");return {message:"Private upload accepted for scanning. Not approved for public use."};}catch{return {error:"Upload not confirmed. Check the library before retrying."};}
}
export async function mediaAction(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff();const action=val(f,"action");
 const permissions:Record<string,string>={f005_category:"media.manage",f005_media_metadata:"media.manage",f005_new_campaign:"fundraising.edit",f005_new_version:"fundraising.edit",f005_save_version:"fundraising.edit",f005_new_slide:"fundraising.edit",f005_save_slide:"fundraising.edit",f005_order_slides:"fundraising.edit",f005_approve_version:"fundraising.publish",f005_approve_slide:"fundraising.publish",f005_activate_campaign:"fundraising.publish",withdraw_slide:"fundraising.publish",review_release:"publishing.review",withdraw_review:"publishing.withdraw"};
 if(!Object.hasOwn(permissions,action)||!hasPermission(staff,permissions[action]))return fail;
 try{
 const id=val(f,"id"),fp=val(f,"fingerprint");if(id&&!uuid.test(id))return fail;const b:Record<string,unknown>={id:id||null};
 if(action==="f005_category"){b.slug=val(f,"slug");b.label=val(f,"label");}
 if(action==="f005_media_metadata"){Object.assign(b,{title:val(f,"title"),alt_text:nullable(f,"alt_text"),category_id:nullable(f,"category_id"),expected_updated_at:val(f,"expected_updated_at")});}
 if(["f005_new_campaign","f005_new_version","f005_save_version"].includes(action)){Object.assign(b,{title:val(f,"title"),summary:val(f,"summary"),description:val(f,"description").split(/\r?\n/).map(x=>x.trim()).filter(Boolean),cover_publication_id:nullable(f,"cover_publication_id"),fingerprint:fp});}
 if(action==="f005_new_campaign"){const fund=val(f,"fund").split("|");const target=val(f,"target_minor");if(!uuid.test(fund[0]||"")||! /^[A-Z]{3}$/.test(fund[1]||"")||(target&&!/^[1-9]\d{0,17}$/.test(target)))return fail;Object.assign(b,{slug:val(f,"slug"),fund_id:fund[0],currency:fund[1],target_minor:target||null,starts_at:date(f,"starts_at"),ends_at:date(f,"ends_at")});}
 if(["f005_new_slide","f005_save_slide"].includes(action)){Object.assign(b,{campaign_id:nullable(f,"campaign_id"),headline:val(f,"headline"),description:nullable(f,"description"),desktop_publication_id:val(f,"desktop_publication_id"),mobile_publication_id:nullable(f,"mobile_publication_id"),cta_label:nullable(f,"cta_label"),cta_destination:nullable(f,"cta_destination"),sort_order:val(f,"sort_order")||"0",priority:val(f,"priority")||"0",starts_at:date(f,"starts_at"),ends_at:date(f,"ends_at"),fingerprint:fp});}
 if(action==="f005_order_slides"){const items=JSON.parse(val(f,"items"));if(!Array.isArray(items)||items.length>100||!items.every(i=>i&&uuid.test(i.id)&&/^[a-f0-9]{64}$/.test(i.fingerprint)&&Number.isInteger(i.sort_order)))return fail;b.items=items;}
 if(["f005_approve_version","f005_approve_slide","review_release"].includes(action)){if(!/^[a-f0-9]{64}$/.test(fp)||val(f,"confirmed")!=="yes")return fail;if(action==="review_release"){const kind=val(f,"kind");if(!["campaign","slide"].includes(kind))return fail;b.kind=kind;b.expected_fingerprint=fp;}else b.fingerprint=fp;}
 if(action==="f005_activate_campaign")b.version_id=val(f,"version_id");
 const result=await cmsRequest<{id?:string;updated?:number}>(action,b);if(!result||(!result.id&&!result.updated))return fail;
 revalidatePath("/admin","layout");return {message:"Saved. Reloaded records reflect the current database state."};
 }catch{return fail;}
}
