import Link from "next/link";
import {notFound} from "next/navigation";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {catalogue,detail} from "@/lib/cms";
import {Progress} from "@/components/admin/cms-progress";
import {uuid,editorialStage} from "@/lib/cms-model";
import {mediaPicker} from "@/lib/media-campaign";
import {Editor,Preview} from "@/components/admin/cms-editor";
import {WorkflowForm,NewDraft} from "@/components/admin/cms-forms";
import {Card,CardHeader,CardTitle,CardContent} from "@/components/ui/card";
import {ErrorState,StatusPill} from "@/components/admin/states";
export default async function Page({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{mode?:string;saved?:string}>}){
 const staff=await requireStaff();const {id}=await params;const {mode="draft",saved}=await searchParams;
 if(!uuid.test(id)||!["draft","review","publish"].includes(mode)||!hasPermission(staff,mode==="draft"?"cms.edit":mode==="review"?"cms.review":"cms.publish"))notFound();
 const cat=await catalogue();if(!cat)return <ErrorState/>;const row=cat.revisions.find(r=>r.id===id);if(!row||(mode==="draft"&&!row.own)||(mode==="review"&&(row.own||row.status!=="in_review"))||(mode==="publish"&&row.status!=="approved"))notFound();
 const d=await detail(id,mode as "draft"|"review"|"publish");const choices=mode==="draft"?await mediaPicker():null;if(!d)return <ErrorState/>;
 const release=cat.releases.filter(x=>x.revision_id===id&&!x.withdrawn_at).sort((a,b)=>Date.parse(b.effective_at)-Date.parse(a.effective_at))[0];
 return <div className="min-w-0 space-y-6 [overflow-wrap:anywhere]"><Link className="text-sm text-primary underline" href="/admin/pages">Back to CMS</Link><div><h1 className="text-3xl font-semibold">{row.title}</h1><p className="mt-2 text-sm text-muted-foreground">{row.route??row.slug} · Version {row.version_no} · <StatusPill status={row.status}/></p></div><Progress status={row.status} release={release}/>{saved==="1"&&<p role="status" className="text-sm text-primary">Draft saved.</p>}
 {mode==="draft"&&d.revision.status==="draft"?<Editor key={d.revision.updated_at} detail={d} menu={row.kind==="menu"} choices={choices??[]}/>:<div className="grid min-w-0 items-start gap-6 xl:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)]"><Preview stage={editorialStage(row.status).label} title={d.revision.title} summary={d.revision.summary} blocks={d.blocks}/><Card className="min-w-0 rounded-xl border-0 shadow-none"><CardHeader><CardTitle>{mode==="review"?"Independent content review":mode==="publish"?"Schedule approved revision":"Revision history"}</CardTitle></CardHeader><CardContent className="space-y-3"><p className="text-sm text-muted-foreground">SEO title: {d.revision.seo_title||"Not set"} · Description: {d.revision.seo_description||"Not set"}</p>{d.revision.review_note&&<p className="text-sm">Review note: {d.revision.review_note}</p>}{mode==="review"&&<WorkflowForm operation="review_draft" id={id} label="Record decision"/>}{mode==="publish"&&(row.own?<p className="rounded-lg bg-muted p-4 text-sm">Another publisher must schedule content you wrote.</p>:<>
 {release&&<p className="text-sm">This version already has a release. <Link className="text-primary underline" href={"/admin/cms/releases/"+release.id}>Check its schedule</Link> before submitting another.</p>}
 <WorkflowForm operation="publish_content" id={id} label="Schedule release"/></>)}{mode==="draft"&&d.revision.status==="approved"&&<WorkflowForm operation="restore_version" id={id} label="Restore as new draft"/>}{mode==="draft"&&row.owns_entry&&<details className="rounded-lg border p-3"><summary>Create another revision</summary><NewDraft entryId={row.entry_id} kind={row.kind}/></details>}</CardContent></Card></div>}
 <section className="border-t pt-5"><h2 className="mb-3 text-lg font-semibold">Version history</h2><div className="divide-y">{cat.revisions.filter(x=>x.entry_id===row.entry_id).sort((a,b)=>b.version_no-a.version_no).map(x=><div key={x.id} className="flex flex-wrap items-center gap-3 py-3 text-sm"><span className="font-medium tabular-nums">Version {x.version_no}</span><StatusPill status={x.status}/><span className="min-w-0 flex-1 basis-40">{x.title}</span>{x.id===id&&<span className="text-muted-foreground">Viewing</span>}{x.own&&hasPermission(staff,"cms.edit")&&<Link className="text-primary underline" href={"/admin/cms/"+x.id+"?mode=draft"}>Inspect<span className="sr-only"> version {x.version_no}</span></Link>}</div>)}</div></section></div>;
}
