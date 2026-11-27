import "server-only";
import {publicRead} from "@/lib/gateway";
export async function intakeConfig(){const r=await publicRead<{contact:boolean;volunteer:boolean;subscribe:boolean}>("intake_status");const siteKey=process.env.HFRF_TURNSTILE_SITE_KEY??"";const ready=Boolean(siteKey&&process.env.HFRF_TURNSTILE_SECRET&&process.env.HFRF_INTAKE_HOSTNAME&&(process.env.HFRF_INTAKE_PROXY_SECRET?.length??0)>=32);return {siteKey:ready?siteKey:"",contact:ready&&r.status==="ok"&&r.data.contact===true,volunteer:ready&&r.status==="ok"&&r.data.volunteer===true};}
