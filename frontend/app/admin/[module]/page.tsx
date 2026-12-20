import {MotionLink as Link} from "@/components/ui/motion-link";
import {WorkspaceHeader} from "@/components/admin/workspace-header";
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
import {catalogue,cmsRequest} from "@/lib/cms";
import {IdentityWorkspace} from "@/components/admin/identity-workspace";
import type {IdentityData,ProvisioningRequest} from "@/lib/identity-model";
import {ProvisioningWorkspace} from "@/components/admin/provisioning-workspace";
import {DonorLinks} from "@/components/admin/donor-links";
import type {LinkReview} from "@/lib/donor-model";
import {hasPermission} from "@/lib/access";
import {RevisionTable,ReleaseTable} from "@/components/admin/cms-catalogue";
import {NewDraft} from "@/components/admin/cms-forms";
import type {Kind} from "@/lib/cms-model";
import {mediaCatalogue,mediaPicker,campaignCatalogue} from "@/lib/media-campaign";
import {MediaWorkspace} from "@/components/admin/media-workspace";
import {CampaignWorkspace} from "@/components/admin/campaign-workspace";
import {financeModules} from "@/lib/finance-model";
import {analyticsModules} from "@/lib/analytics-model";
import {analyticsData} from "@/lib/analytics";
import {AnalyticsWorkspace} from "@/components/admin/analytics-workspace";
import {operationModules} from "@/lib/operations-model";
import {operationData} from "@/lib/operations";
import {OperationsWorkspace} from "@/components/admin/operations-workspace";
import {financeData} from "@/lib/finance";
import {FinanceWorkspace} from "@/components/admin/finance-workspace";
import {uuid} from "@/lib/cms-model";
export default async function Module({params,searchParams}:{params:Promise<{module:string}>;searchParams:Promise<{period?:string;project?:string}>}){
 const staff=await requireStaff();const {module}=await params;const w=workspace(module);if(!w||!canAccess(staff,module))notFound();
 if(module==="users"){const data=await cmsRequest<IdentityData>("f013_list",{});if(!data||!Array.isArray(data.users)||!Array.isArray(data.roles)||!Array.isArray(data.scopes)||!Array.isArray(data.requests))return <ErrorState/>;const request=hasPermission(staff,"iam.staff_request"),review=hasPermission(staff,"iam.staff_review"),superRole=staff.roles.some(r=>r.code==="staff_super_admin"&&r.scope_id===null),provision=request&&superRole&&staff.roles.some(r=>r.code==="staff_platform_admin"&&r.scope_id===null),provisionReview=review&&!superRole&&!staff.roles.some(r=>r.code==="staff_platform_admin");const rows=provision||provisionReview?await cmsRequest<ProvisioningRequest[]>("f0132_list",{}):null;return <div className="hfrf-module space-y-5"><WorkspaceHeader title="Users & Roles" group="System" description="Staff access governance. Create and confirm Auth identities separately using the trusted Auth console; never enter passwords, MFA secrets or tokens here. Platform administrator and reviewer assignments are owner-managed. Changes require an independent decision."/>{(provision||provisionReview)&&<ProvisioningWorkspace data={data} rows={Array.isArray(rows)?rows:null} request={provision} review={provisionReview}/>}<IdentityWorkspace data={data} request={request} review={review} showHeader={false}/></div>;}
 if(module==="donor-links"){const rows=await cmsRequest<LinkReview[]>("f010_link_list",{});return rows?<DonorLinks rows={rows} propose={hasPermission(staff,"fundraising.link_request")} review={hasPermission(staff,"fundraising.link_review")}/>:<ErrorState/>;}
 if(Object.hasOwn(analyticsModules,module)){const q=await searchParams;const project=typeof q.project==="string"&&uuid.test(q.project)?q.project:null;const period=typeof q.period==="string"&&uuid.test(q.period)?q.period:null;const data=await analyticsData(staff,module,project,period);return <AnalyticsWorkspace module={module} name={w.label} staff={staff} data={data} project={project} period={period}/>;}
 if(Object.hasOwn(operationModules,module)){const data=await operationData(staff,module);return <OperationsWorkspace module={module} name={w.label} staff={staff} data={data}/>;}
 if(Object.hasOwn(financeModules,module)){const q=await searchParams;const period=typeof q.period==="string"&&uuid.test(q.period)?q.period:null;const data=await financeData(staff,module,period);return <FinanceWorkspace module={module} title={w.label} staff={staff} data={data} period={period}/>;}
 if(module==="media"){const [data,choices]=await Promise.all([mediaCatalogue(),mediaPicker()]);return data&&choices?<MediaWorkspace data={data} choices={choices} manage={hasPermission(staff,"media.manage")}/>:<ErrorState/>;}
 if(module==="campaigns"||module==="sliders"){const [data,choices]=await Promise.all([campaignCatalogue(),mediaPicker()]);return data?<CampaignWorkspace data={data} choices={choices??[]} staff={staff} slidesOnly={module==="sliders"}/>:<ErrorState/>;}
 if(module==="notifications"){const d=await getDashboard();return <><WorkspaceHeader title={"Notifications"} group="Workspace" description={"Your personal notifications. Only records assigned to your account are displayed."}/>{d?.notifications?<Card><CardContent className="p-6"><p className="mb-3 text-sm text-muted-foreground">{d.unread_notifications} unread · latest 100 notifications</p><Notifications items={d.notifications}/></CardContent></Card>:<ErrorState/>}</>}
 const kinds:Record<string,Kind[]>={pages:["page"],homepage:["page"],articles:["article","news"],stories:["story"],navigation:["menu"],seo:["page","article","news","story"]};
 if(kinds[module]){const c=await catalogue();if(!c)return <ErrorState/>;const rows=c.revisions.filter(r=>kinds[module].includes(r.kind)&&(module!=="homepage"||r.route==="/"));const releases=c.releases.filter(r=>kinds[module].includes(r.kind)&&(module!=="homepage"||r.route==="/"));return <div className="min-w-0 space-y-6">
 <WorkspaceHeader title={w.label} group="Website Studio" description="Browse up to 200 recent revisions and releases you can access. Drafts stay private until reviewed and released."/>
 {hasPermission(staff,"cms.edit")&&<details className="group rounded-xl bg-card px-4 sm:px-6">
 <summary className="cursor-pointer py-4 font-semibold text-primary">Create content</summary>
 <div className="border-t py-5"><NewDraft kind={kinds[module][0]} home={module==="homepage"}/></div></details>}
 <section className="min-w-0 space-y-4" aria-labelledby="cms-revisions">
 <h2 id="cms-revisions" className="text-xl font-semibold">Revisions <span className="ml-2 text-sm font-normal tabular-nums text-muted-foreground">{rows.length}</span></h2>
 <RevisionTable rows={rows} staff={staff}/></section>
 <section className="min-w-0 space-y-4 border-t pt-6" aria-labelledby="cms-releases">
 <h2 id="cms-releases" className="text-xl font-semibold">Release history <span className="ml-2 text-sm font-normal tabular-nums text-muted-foreground">{releases.length}</span></h2>
 <ReleaseTable rows={releases} staff={staff}/></section></div>;}
 return <><WorkspaceHeader group={w.group} title={w.label} description="Administrative module foundation."/><Card className="mt-7"><CardHeader><CardTitle className="flex items-center gap-2"><LockKeyhole size={18}/> Authorized module foundation</CardTitle><CardDescription>No operational records are exposed here.</CardDescription></CardHeader><CardContent><p className="mb-5 max-w-xl text-sm text-muted-foreground">This route is reserved for the {w.label.toLowerCase()} workspace. Your staff session has the required module access. The module’s data services and permission-aware actions must still be implemented before real records can be displayed or edited.</p><Button asChild variant="outline"><Link href="/admin">Return to overview</Link></Button></CardContent></Card></>
}
