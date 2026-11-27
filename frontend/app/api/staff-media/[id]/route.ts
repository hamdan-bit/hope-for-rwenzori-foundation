import {staffSession,readTokens} from "@/lib/staff-auth";
import {uuid} from "@/lib/cms-model";
export const dynamic="force-dynamic";
const headers={"Cache-Control":"no-store, private, max-age=0","X-Content-Type-Options":"nosniff","Content-Security-Policy":"default-src 'none'; sandbox"};
export async function GET(_:Request,{params}:{params:Promise<{id:string}>}){
 const {id}=await params;if(!uuid.test(id)||(await staffSession()).status!=="ready")return new Response(null,{status:404,headers});
 try{const {access_token}=await readTokens();const res=await fetch("https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service/preview-media/"+id,{method:"POST",headers:{Authorization:"Bearer "+access_token},redirect:"error",cache:"no-store",signal:AbortSignal.timeout(25000)});const mime=res.headers.get("Content-Type")||"";if(!res.ok||!["image/png","image/jpeg","image/webp"].includes(mime))return new Response(null,{status:404,headers});const bytes=await res.arrayBuffer();if(bytes.byteLength>3145728)return new Response(null,{status:404,headers});return new Response(bytes,{headers:{...headers,"Content-Type":mime}});}catch{return new Response(null,{status:503,headers});}
}
