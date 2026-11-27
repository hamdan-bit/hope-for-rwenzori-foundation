import "server-only";
import {cmsRequest} from "@/lib/cms";
import {hasPermission,type Staff} from "@/lib/access";
import {resources,analyticsModules,scopedCodes,type Row} from "@/lib/analytics-model";
export async function analyticsData(staff:Staff,module:string,project:string|null,period:string|null){
 const names=(analyticsModules[module]??[]).filter(k=>resources[k]?.some(p=>scopedCodes.includes(p)?staff.permissions.some(x=>x.code===p&&x.scope_id!==null):hasPermission(staff,p))&&(k!=="progress"||Boolean(project&&period)));
 const values=await Promise.all(names.map(async k=>[k,await cmsRequest<Row[]>("f008_read",{resource:k,...(k==="progress"?{project_id:project,id:period}:{})})] as const));return Object.fromEntries(values) as Record<string,Row[]|null>;
}
