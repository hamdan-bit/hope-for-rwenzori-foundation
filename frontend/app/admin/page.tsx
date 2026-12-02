import {requireStaff} from "@/lib/staff-auth";
import {getDashboard} from "@/lib/dashboard";
import {OverviewWorkspace} from "@/components/admin/overview-workspace";
export const dynamic="force-dynamic";
export default async function AdminOverview(){
 const staff=await requireStaff();
 const d=await getDashboard();
 return <OverviewWorkspace staff={staff} d={d}/>;
}
