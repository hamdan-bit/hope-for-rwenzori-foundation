import "server-only";
import {cmsRequest} from "@/lib/cms";
import {hasPermission,type Staff} from "@/lib/access";
import {resources,financeModules,type Row} from "@/lib/finance-model";
export async function financeData(staff:Staff,module:string,period:string|null){const names=(financeModules[module]??[]).filter(r=>resources[r]?.some(p=>hasPermission(staff,p))&&(!["ledger_report","budget_report"].includes(r)||period));const values=await Promise.all(names.map(async r=>[r,await cmsRequest<Row[]>("f006_read",{resource:r,id:["ledger_report","budget_report"].includes(r)?period:null})] as const));return Object.fromEntries(values) as Record<string,Row[]|null>;}
