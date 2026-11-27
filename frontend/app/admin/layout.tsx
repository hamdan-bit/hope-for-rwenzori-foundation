import { AdminShell } from "@/components/admin-shell";
import type { Metadata } from "next";
export const metadata:Metadata={title:"Administrative workspace",robots:{index:false,follow:false}};
export default function Layout({children}:{children:React.ReactNode}){return <AdminShell>{children}</AdminShell>}
