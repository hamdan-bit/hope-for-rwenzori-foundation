import {MotionLink as Link} from "@/components/ui/motion-link";
import {Activity,FileText,ShieldCheck,Bell,ArrowRight,ClipboardCheck,Layers3} from "lucide-react";
import {Card,CardHeader,CardTitle,CardDescription,CardContent} from "@/components/ui/card";
import {Button} from "@/components/ui/button";
import {requireStaff} from "@/lib/staff-auth";
import {canAccess} from "@/lib/access";
import {getDashboard} from "@/lib/dashboard";
import {groups} from "@/lib/workspaces";
import {ActivityChart,ActivityFeed} from "@/components/admin/activity";
import {ContentTable} from "@/components/admin/content-table";
import {Notifications} from "@/components/admin/notifications";
import {WorkspaceHeader} from "@/components/admin/workspace-header";
import {WorkspaceDirectory} from "@/components/admin/workspace-directory";
import {ErrorState} from "@/components/admin/states";
export const dynamic="force-dynamic";
export default async function AdminOverview(){
 const staff=await requireStaff();const d=await getDashboard();const available=groups.map(g=>({name:g.name,items:g.items.filter(([key])=>key!=="overview"&&canAccess(staff,key))})).filter(g=>g.items.length>0);const links=available.flatMap(g=>g.items);
 const metrics=[{name:"Staff session",value:"Verified",icon:ShieldCheck,caption:"MFA authenticated"},{name:"Available workspaces",value:String(links.length),icon:Activity,caption:"Based on assigned permissions"}];
 if(d?.content_counts?.own_drafts!=null)metrics.push({name:"My drafts",value:String(d.content_counts.own_drafts),icon:FileText,caption:"Your draft revisions"});
 if(d?.content_counts?.review_queue!=null)metrics.push({name:"Review queue",value:String(d.content_counts.review_queue),icon:ClipboardCheck,caption:"Other authors awaiting review"});
 if(d?.unread_notifications!=null)metrics.push({name:"Unread notifications",value:String(d.unread_notifications),icon:Bell,caption:"Assigned to you"});
 return <div className="hfrf-overview min-w-0 space-y-6"><WorkspaceHeader group="Workspace" title="Foundation overview" description={"Welcome, "+staff.display_name+". Your personal work and authorized modules."}/>
 <section aria-label="Your workspace metrics" className="hfrf-metric-grid">{metrics.map(x=><Card key={x.name} className="hfrf-metric-card"><CardContent className="flex min-w-0 flex-col gap-3 p-4 sm:p-5"><div className="flex items-center justify-between gap-2"><p className="text-sm font-medium text-muted-foreground">{x.name}</p><span className="hfrf-metric-icon"><x.icon aria-hidden="true" size={20}/></span></div><p className="hfrf-metric-value break-words font-semibold tabular-nums">{x.value}</p><p className="text-xs text-muted-foreground">{x.caption}</p></CardContent></Card>)}</section>
 {!d?<ErrorState><Button asChild variant="outline" className="mt-3"><a href="/admin">Retry</a></Button></ErrorState>:<>
 <div className="hfrf-overview-activity grid min-w-0 gap-5"><Card><CardHeader><CardTitle>Personal activity</CardTitle><CardDescription>Audited changes, not organizational performance.</CardDescription></CardHeader><CardContent><ActivityChart days={d.activity_days}/></CardContent></Card><Card><CardHeader><CardTitle>Recent activity</CardTitle><CardDescription>Latest personal audit events, without record details.</CardDescription></CardHeader><CardContent><ActivityFeed items={d.activity.slice(0,6)}/></CardContent></Card></div>
 {d.content_rows&&<Card className="min-w-0"><CardHeader><CardTitle>Content workspace</CardTitle><CardDescription>Your own revisions and independently reviewable submissions.</CardDescription></CardHeader><CardContent><ContentTable rows={d.content_rows} totalVisible={d.content_counts?.total_visible}/></CardContent></Card>}
 {d.notifications&&<Card><CardHeader><CardTitle>Notifications</CardTitle><CardDescription>Your personal notifications.</CardDescription></CardHeader><CardContent><Notifications items={d.notifications.slice(0,5)}/><Button asChild variant="outline" className="mt-4"><Link href="/admin/notifications">All notifications <ArrowRight size={15}/></Link></Button></CardContent></Card>}
 </>}
 <section aria-labelledby="workspace-directory-title" className="min-w-0 space-y-3"><div className="flex items-center gap-2"><Layers3 className="text-primary" size={20} aria-hidden="true"/><h2 id="workspace-directory-title" className="text-xl font-semibold">Your workspaces</h2></div><p className="text-sm text-muted-foreground">Only workspaces available to your assigned role.</p><WorkspaceDirectory groups={available}/></section><Card><CardHeader><CardTitle>Your assigned roles</CardTitle><CardDescription>Verified by the live IAM service.</CardDescription></CardHeader><CardContent className="flex flex-wrap gap-2">{staff.roles.map((r,i)=><p key={i} className="rounded-lg border bg-muted px-3 py-2 text-sm break-words min-w-0">{r.name} · {r.scope_id?"Assigned scope":"Global"}</p>)}</CardContent></Card></div>;
}
