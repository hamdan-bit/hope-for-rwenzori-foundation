import "server-only";
import {cache} from "react";
import {requireStaff,readTokens} from "@/lib/staff-auth";
import {adminRequest} from "@/lib/gateway";
import type {Catalogue,Detail} from "@/lib/cms-model";
export async function cmsRequest<T>(action:string,args:Record<string,unknown>):Promise<T|null>{await requireStaff();const {access_token}=await readTokens();const r=await adminRequest(access_token,action,args);return r.status==="ok"?r.data as T:null;}
export const catalogue=cache(async()=>{const r=await cmsRequest<Catalogue>("cms_catalogue",{});return r&&Array.isArray(r.revisions)&&Array.isArray(r.releases)?r:null;});
export async function detail(id:string,mode:"draft"|"review"|"publish"){const r=await cmsRequest<Detail>(mode==="draft"?"draft_detail":mode==="review"?"review_detail":"cms_inspect_approved",{id});return r&&r.revision&&Array.isArray(r.blocks)?r:null;}
