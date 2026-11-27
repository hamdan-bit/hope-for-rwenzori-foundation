import { gatewayHealth } from "@/lib/gateway";
export const dynamic="force-dynamic";
export async function GET(){const backend=await gatewayHealth();return Response.json({application:"hfrf-mis-frontend",environment:"development",frontend:"ok",backend},{headers:{"Cache-Control":"no-store"},status:backend==="available"?200:503});}
