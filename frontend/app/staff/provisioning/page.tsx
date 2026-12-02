import {RecipientProvisioning} from "@/components/recipient-provisioning";
export const dynamic="force-dynamic";
export default function ProvisioningPage(){
 const key=process.env.HFRF_SUPABASE_PUBLISHABLE_KEY||"";
 const enabled=process.env.HFRF_PROVISIONING_CREDENTIALS_ENABLED==="true"&&key.startsWith("sb_publishable_")&&(process.env.HFRF_SUPABASE_URL||"https://svcyongnjgfzvgygsuhv.supabase.co").replace(/\/$/,"")==="https://svcyongnjgfzvgygsuhv.supabase.co";
 return <div className="w-full max-w-lg space-y-4"><h1 className="text-2xl font-semibold">Supervised staff enrollment</h1>{enabled?<RecipientProvisioning publishableKey={key}/>:<p role="status">Credential setup is unavailable. Contact the foundation administrator.</p>}</div>;
}
