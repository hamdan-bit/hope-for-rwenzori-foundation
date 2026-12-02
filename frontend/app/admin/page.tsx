import {MotionLink as Link} from "@/components/ui/motion-link";
import {Activity,FileText,ShieldCheck,Bell,ArrowRight,ClipboardCheck} from "lucide-react";
import {Card,CardHeader,CardTitle,CardDescription,CardContent} from "@/components/ui/card";
import {Button} from "@/components/ui/button";
import {requireStaff} from "@/lib/staff-auth";
import {canAccess} from "@/lib/access";
import {getDashboard} from "@/lib/dashboard";
import {groups} from "@/lib/workspaces";
import {ActivityChart,ActivityFeed} from "@/components/admin/activity";
import {ContentTable} from "@/components/admin/content-table";
import {Notifications} from "@/components/admin/notifications";
import {ErrorState} from "@/components/admin/states";
export const dynamic="force-dynamic";
export default async function AdminOverview(){
 const staff=await requireStaff();const d=await getDashboard();const links=groups.flatMap(g=>g.items).filter(([key])=>key!=="overview"&&canAccess(staff,key));
 const metrics=[{name:"Staff session",value:"Verified",icon:ShieldCheck,caption:"MFA authenticated"},{name:"Available workspaces",value:String(links.length),icon:Activity,caption:"Based on assigned permissions"}];
 if(d?.content_counts?.own_drafts!=null)metrics.push({name:"My drafts",value:String(d.content_counts.own_drafts),icon:FileText,caption:"Your draft revisions"});
 if(d?.content_counts?.review_queue!=null)metrics.push({name:"Review queue",value:String(d.content_counts.review_queue),icon:ClipboardCheck,caption:"Other authors awaiting review"});
 if(d?.unread_notifications!=null)metrics.push({name:"Unread notifications",value:String(d.unread_notifications),icon:Bell,caption:"Assigned to you"});
 return <div className="min-w-0 space-y-6"><div><p className="eyebrow">Workspace / Overview</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">Foundation overview</h1><p className="mt-2 text-sm text-muted-foreground">Welcome, {staff.display_name}. Your personal work and authorized modules.</p></div>
 <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{metrics.map(x=><Card key={x.name} className="hfrf-interactive-card"><CardHeader><CardDescription className="flex items-center justify-between gap-2">{x.name}<x.icon className="shrink-0 text-primary" size={18}/></CardDescription><CardTitle className="break-words text-2xl">{x.value}</CardTitle></CardHeader><CardContent><p className="text-xs text-muted-foreground">{x.caption}</p></CardContent></Card>)}</div>
 {!d?<ErrorState><Button asChild variant="outline" className="mt-3"><a href="/admin">Retry</a></Button></ErrorState>:<>
 <div className="grid min-w-0 gap-5 xl:grid-cols-2"><Card><CardHeader><CardTitle>Personal activity</CardTitle><CardDescription>Audited changes, not organizational performance.</CardDescription></CardHeader><CardContent><ActivityChart days={d.activity_days}/></CardContent></Card><Card><CardHeader><CardTitle>Recent activity</CardTitle><CardDescription>Latest personal audit events, without record details.</CardDescription></CardHeader><CardContent><ActivityFeed items={d.activity.slice(0,6)}/></CardContent></Card></div>
 {d.content_rows&&<Card className="min-w-0"><CardHeader><CardTitle>Content workspace</CardTitle><CardDescription>Your own revisions and independently reviewable submissions.</CardDescription></CardHeader><CardContent><ContentTable rows={d.content_rows} totalVisible={d.content_counts?.total_visible}/></CardContent></Card>}
 {d.notifications&&<Card><CardHeader><CardTitle>Notifications</CardTitle><CardDescription>Your personal notifications.</CardDescription></CardHeader><CardContent><Notifications items={d.notifications.slice(0,5)}/><Button asChild variant="outline" className="mt-4"><Link href="/admin/notifications">All notifications <ArrowRight size={15}/></Link></Button></CardContent></Card>}
 </>}
 <div className="grid gap-5 lg:grid-cols-2"><Card><CardHeader><CardTitle>Quick access</CardTitle><CardDescription>Only workspaces available to your role.</CardDescription></CardHeader><CardContent className="grid gap-2 sm:grid-cols-2">{links.map(([key,label])=><Link key={key} className="hfrf-interactive-card flex min-h-11 min-w-0 items-center justify-between gap-2 rounded-lg border p-3 text-sm hover:bg-accent" href={"/admin/"+key}><span>{label}</span><ArrowRight className="shrink-0" size={15}/></Link>)}</CardContent></Card><Card><CardHeader><CardTitle>Your assigned roles</CardTitle><CardDescription>Verified by the live IAM service.</CardDescription></CardHeader><CardContent className="space-y-2">{staff.roles.map((r,i)=><p key={i} className="rounded-lg bg-muted p-3 text-sm">{r.name} · {r.scope_id?"Assigned scope":"Global"}</p>)}</CardContent></Card></div></div>;
}
