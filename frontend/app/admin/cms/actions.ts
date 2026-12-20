"use server";
import {redirect} from "next/navigation";
import {revalidatePath} from "next/cache";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {uuid,routeFor,kinds,normalizeBlocks,type Kind,type Block} from "@/lib/cms-model";
export type State={error?:string};
const val=(f:FormData,k:string)=>typeof f.get(k)==="string"?String(f.get(k)):"";
const fail={error:"Operation rejected or service unavailable. Check your permissions, fields and current revision. Reload before retrying a conflict."};
const refresh=()=>revalidatePath("/admin","layout");
async function allowed(code:string){return hasPermission(await requireStaff(),code);}
export async function createDraft(_:State,f:FormData):Promise<State>{
 if(!await allowed("cms.edit"))return fail;
 const kind=val(f,"kind") as Kind,slug=val(f,"slug").trim(),title=val(f,"title").trim(),route=val(f,"route").trim(),id=val(f,"entry_id");
 if(!["page","news","article","story","menu"].includes(kind)||!title||title.length>250||(!id&&!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug))||(id&&!uuid.test(id)))return fail;
 const result=await cmsRequest<{id:string}>("new_draft",id?{id,title}:{kind,slug,title,route:routeFor(kind,slug,route)});
 if(!result?.id||!uuid.test(result.id))return fail;refresh();redirect("/admin/cms/"+result.id+"?mode=draft");
}
export async function saveDraft(_:State,f:FormData):Promise<State>{
 if(!await allowed("cms.edit"))return fail;
 const id=val(f,"id"),stamp=val(f,"expected_updated_at"),title=val(f,"title").trim();
 if(!uuid.test(id)||!stamp||!title||title.length>250)return fail;
 let blocks:Block[];
 try{const raw=val(f,"blocks");if(raw.length>110000)return fail;const parsed=JSON.parse(raw);if(!Array.isArray(parsed)||parsed.length<1||parsed.length>100||parsed.some(b=>!b||!kinds.includes(b.kind)))return fail;blocks=normalizeBlocks(parsed);}catch{return fail;}
 const result=await cmsRequest<{id:string}>("save_draft",{id,expected_updated_at:stamp,title,summary:val(f,"summary").trim()||null,seo_title:val(f,"seo_title").trim()||null,seo_description:val(f,"seo_description").trim()||null,blocks});
 if(!result?.id)return fail;refresh();redirect("/admin/cms/"+id+"?mode=draft&saved=1");
}
export async function workflow(_:State,f:FormData):Promise<State>{
 const action=val(f,"operation"),id=val(f,"id");
 const permissions:Record<string,string>={submit_draft:"cms.edit",review_draft:"cms.review",restore_version:"cms.edit",publish_content:"cms.publish",withdraw_content:"cms.publish",review_release:"publishing.review",withdraw_review:"publishing.withdraw"};
 if(!Object.hasOwn(permissions,action)||!uuid.test(id)||!await allowed(permissions[action]))return fail;
 const args:Record<string,unknown>={id};
 if(action==="review_draft"){const decision=val(f,"decision"),note=val(f,"note").trim();if(!["approved","rejected"].includes(decision)||note.length>2000||(decision==="rejected"&&!note))return fail;args.decision=decision;args.note=note||null;}
 if(action==="publish_content"){const start=val(f,"effective_at"),end=val(f,"expires_at");const parse=(s:string)=>/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(s)&&Number.isFinite(Date.parse(s+"Z"))?s+":00Z":null;const a=start?parse(start):null,b=end?parse(end):null;if((start&&!a)||(end&&!b)||(b&&Date.parse(b)<= (a?Date.parse(a):Date.now())))return fail;args.effective_at=a;args.expires_at=b;}
 if(action==="review_release"){const fp=val(f,"fingerprint");if(!/^[0-9a-f]{64}$/.test(fp)||val(f,"confirmed")!=="yes")return fail;args.kind="content";args.expected_fingerprint=fp;}
 const result=await cmsRequest<{id:string}>(action,args);
 if(!result?.id)return {error:action==="publish_content"
   ?"We couldn’t confirm the schedule. Check Release history before trying again. The publisher must be different from the author."
   :"We couldn’t confirm this change. Check the latest status in the CMS before trying again."};
 refresh();if(action==="restore_version")redirect("/admin/cms/"+result.id+"?mode=draft");
 redirect("/admin/pages");
}
