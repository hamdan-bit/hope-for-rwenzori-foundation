import "server-only";
import {cache} from "react";
import {requireStaff,readTokens} from "@/lib/staff-auth";
export type ContentRow={id:string;title:string;kind:string;status:string;version_no:number;updated_at:string;relationship:string};
export type Notice={notification_id:string;kind:string;title:string;body:string|null;created_at:string;read_at:string|null};
export type Dashboard={activity:{domain:string;action:string;occurred_at:string}[];activity_days:{day:string;count:number}[];content_counts?:{own_drafts:number|null;own_in_review:number|null;review_queue:number|null;total_visible:number};content_rows?:ContentRow[];unread_notifications?:number;notifications?:Notice[]};
const origin="https://svcyongnjgfzvgygsuhv.supabase.co";
export const getDashboard=cache(async():Promise<Dashboard|null>=>{
 await requireStaff();
 try {
 const base=(process.env.HFRF_API_BASE_URL||origin+"/functions/v1/hfrf-service").replace(/\/$/,"");
 if(new URL(base).origin!==origin)return null;
 const {access_token}=await readTokens();
 const res=await fetch(base+"/dashboard",{method:"POST",headers:{Authorization:"Bearer "+access_token,"Content-Type":"application/json"},body:"{}",cache:"no-store",signal:AbortSignal.timeout(10000)});
 if(!res.ok)return null;
 const j=await res.json();const d=j.data;
 if(j.version!==1||!d||!Array.isArray(d.activity)||!Array.isArray(d.activity_days))return null;
 return d as Dashboard;
 }catch{return null;}
});
