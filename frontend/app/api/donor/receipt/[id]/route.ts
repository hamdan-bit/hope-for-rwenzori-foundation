import {donorRequest} from "@/lib/donor-auth";
import {minorLabel} from "@/lib/public-model";
import {uuid} from "@/lib/cms-model";
import type {Row} from "@/lib/donor-model";
export const dynamic="force-dynamic";
const headers={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff","Referrer-Policy":"no-referrer","X-Robots-Tag":"noindex, nofollow","Content-Security-Policy":"default-src 'none'; sandbox"};
const clean=(v:Row[string]|undefined)=>String(v??"").replace(/[\u0000-\u001f\u007f]/g," ");
export async function GET(_r:Request,{params}:{params:Promise<{id:string}>}){const {id}=await params;const data=uuid.test(id)?await donorRequest<Row>("receipt",{id}):null;if(!data)return new Response("Receipt unavailable",{status:404,headers});const amount=(k:string)=>minorLabel(String(data[k]??""),Number(data.minor_unit),String(data.currency??""))??"Unavailable";const body=["Hope for Rwenzori Foundation","Private receipt record extract (not an official signed receipt)","Receipt: "+clean(data.receipt_number),"Donation reference: "+clean(data.reference),"Issued: "+clean(data.issued_at),"Confirmed: "+clean(data.confirmed_at),"Confirmed amount: "+amount("amount_minor"),"Confirmed refunds: "+amount("refunded_minor"),"Retrieved from the authenticated donor portal."].join("\n");return new Response(body,{headers:{...headers,"Content-Type":"text/plain; charset=utf-8","Content-Disposition":"attachment; filename=\"receipt-record.txt\""}});}
