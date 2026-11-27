import {AdminShell} from "@/components/admin-shell";
import {requireStaff} from "@/lib/staff-auth";
import type {Metadata} from "next";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Administrative workspace",robots:{index:false,follow:false}};
export default async function Layout({children}:{children:React.ReactNode}){const staff=await requireStaff();return <AdminShell staff={staff}>{children}</AdminShell>}
