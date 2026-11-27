"use server";
import {revalidatePath} from "next/cache";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {isMoney,signedMoney,exactSum} from "@/lib/finance-model";
import {uuid} from "@/lib/cms-model";
export type State={message?:string;error?:string};
const val=(f:FormData,k:string)=>typeof f.get(k)==="string"?String(f.get(k)).trim():"";
const fail={error:"Operation rejected or unavailable. Check current permissions, approved references, amounts and evidence. Reload before retrying."};
export async function financeAction(_:State,f:FormData):Promise<State>{
 const staff=await requireStaff(),a=val(f,"action");
 const perms:Record<string,string>={f006_create_donor:"fundraising.donors",f006_record_offline:"fundraising.record",f006_post_payment:"finance.post_verified",f006_post_refund:"finance.post_verified",f006_new_budget:"finance.budget",f006_approve_budget:"finance.budget_approve",f006_new_expense:"finance.expense_request",approve_expense:"finance.expense_approve",f006_new_reconciliation:"finance.reconcile",f006_match_line:"finance.reconcile"};
 if(!Object.hasOwn(perms,a)||!hasPermission(staff,perms[a]))return fail;
 try{
 const id=val(f,"id"),b:Record<string,unknown>={id:id||null};if(id&&!uuid.test(id))return fail;
 const put=(keys:string[])=>keys.forEach(k=>b[k]=val(f,k)||null);
 const money=(key:string)=>{const s=val(f,key);if(!isMoney(s))throw Error("Invalid amount");b[key]=s;};
 const rows=(keys:string[],amountKey="amount_minor")=>{const cols=keys.map(k=>f.getAll(k).map(x=>String(x).trim()));if(!cols.length||!cols[0].length||cols[0].length>100||cols.some(c=>c.length!==cols[0].length))throw Error("Invalid rows");return cols[0].map((_,i)=>{const row=Object.fromEntries(keys.map((k,j)=>[k,cols[j][i]||null]));if(!isMoney(String(row[amountKey]??"")))throw Error("Invalid amount");return row;});};
 if(a==="f006_create_donor")put(["kind","display_name","organisation_name","email","phone"]);
 if(a==="f006_record_offline"){put(["reference","donor_id"]);money("amount_minor");b.is_anonymous=true;const x=rows(["fund_id","campaign_id","amount_minor"]);if(exactSum(x.map(v=>String(v.amount_minor)))!==b.amount_minor)return {error:"Allocations must add up to the donation amount."};b.allocations=x;}
 if(a==="f006_new_budget"){put(["name","period_id","fund_id"]);b.lines=rows(["account_id","amount_minor","description"]);}
 if(a==="f006_approve_budget"){put(["fingerprint"]);if(!/^[a-f0-9]{64}$/.test(String(b.fingerprint)))return fail;}
 if(a==="f006_new_expense"){put(["reference","budget_line_id","description"]);money("amount_minor");}
 if(a==="approve_expense"){put(["decision","reason"]);if(!["approved","rejected"].includes(String(b.decision)))return fail;}
 if(a==="f006_post_payment"||a==="f006_post_refund"){put(["period_id"]);if(a==="f006_post_refund")b.splits=rows(["allocation_id","amount_minor"]);}
 if(a==="f006_new_reconciliation"){put(["account_id","period_id","statement_reference"]);const s=val(f,"statement_minor");if(!signedMoney(s))return fail;b.statement_minor=s;}
 if(a==="f006_match_line")put(["journal_line_id","external_reference"]);
 if(a.includes("post_")||a==="f006_approve_budget"||a==="approve_expense"){if(val(f,"confirmed")!=="yes")return fail;}
 const result=await cmsRequest<{id?:string;status?:string}>(a,b);if(!result?.id)return fail;
 revalidatePath("/admin","layout");
 return {message:result.status==="reconciliation"?"Posting blocked. The verified event remains in reconciliation.":result.status==="processed"?"Existing verified event posted or already processed. No payment initiated.":"Saved. Review the refreshed records."};
 }catch{return fail;}
}
