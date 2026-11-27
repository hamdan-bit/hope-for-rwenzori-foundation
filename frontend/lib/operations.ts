import "server-only";
import {cmsRequest} from "@/lib/cms";
import {hasPermission,type Staff} from "@/lib/access";
import {resources,operationModules,scopedCodes,type Row} from "@/lib/operations-model";
export async function operationData(staff:Staff,module:string){
 const names=(operationModules[module]??[]).filter(k=>resources[k]?.some(p=>scopedCodes.includes(p)?staff.permissions.some(x=>x.code===p&&x.scope_id!==null):hasPermission(staff,p)));
 const values=await Promise.all(names.map(async k=>[k,await cmsRequest<Row[]>("f007_read",{resource:k})] as const));
 return Object.fromEntries(values) as Record<string,Row[]|null>;
}
