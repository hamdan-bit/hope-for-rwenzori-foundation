import Link from "next/link";
import { notFound } from "next/navigation";
import { LockKeyhole } from "lucide-react";
import { Card,CardContent,CardHeader,CardTitle,CardDescription } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { workspace } from "@/lib/workspaces";
import {requireStaff} from "@/lib/staff-auth";
import {canAccess} from "@/lib/access";
import {getDashboard} from "@/lib/dashboard";
import {Notifications} from "@/components/admin/notifications";
import {ContentTable} from "@/components/admin/content-table";
import {ErrorState,EmptyState} from "@/components/admin/states";
export default async function Module({params}:{params:Promise<{module:string}>}){
 const staff=await requireStaff();const {module}=await params;const w=workspace(module);if(!w||!canAccess(staff,module))notFound();
 if(module==="notifications"){const d=await getDashboard();return <><h1 className="mb-6 text-3xl font-semibold">Notifications</h1>{d?.notifications?<Card><CardContent className="p-6"><p className="mb-3 text-sm text-muted-foreground">{d.unread_notifications} unread · latest 100 notifications</p><Notifications items={d.notifications}/></CardContent></Card>:<ErrorState/>}</>}
 const kinds:Record<string,string[]>={pages:["page"],articles:["article","news"],stories:["story"],navigation:["menu"]};
 if(kinds[module]){const d=await getDashboard();return <><h1 className="mb-6 text-3xl font-semibold">{w.label}</h1>{!d?<ErrorState/>:d.content_rows?<Card><CardHeader><CardTitle>Authorized revisions</CardTitle><CardDescription>Latest 100 authorized CMS revisions across all types; editing is planned for F004.</CardDescription></CardHeader><CardContent><ContentTable rows={d.content_rows.filter(r=>kinds[module].includes(r.kind))}/></CardContent></Card>:<EmptyState title="No revision-list capability" description="Your publication role does not include draft or review queue access."/>}</> }
 return <><p className="eyebrow">{w.group}</p><h1 className="mt-3 text-3xl font-semibold tracking-tight">{w.label}</h1><p className="mt-2 text-sm text-muted-foreground">Administrative module foundation.</p><Card className="mt-7"><CardHeader><CardTitle className="flex items-center gap-2"><LockKeyhole size={18}/> Authorized module foundation</CardTitle><CardDescription>No operational records are exposed here.</CardDescription></CardHeader><CardContent><p className="mb-5 max-w-xl text-sm text-muted-foreground">This route is reserved for the {w.label.toLowerCase()} workspace. Your staff session has the required module access. The module’s data services and permission-aware actions must still be implemented before real records can be displayed or edited.</p><Button asChild variant="outline"><Link href="/admin">Return to overview</Link></Button></CardContent></Card></>
}
