import Link from "next/link";
import {notFound} from "next/navigation";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {catalogue,cmsRequest} from "@/lib/cms";
import {Progress} from "@/components/admin/cms-progress";
import {uuid,formatSchedule,releaseLabel,type Block} from "@/lib/cms-model";
import {mediaPicker} from "@/lib/media-campaign";
import {Preview} from "@/components/admin/cms-editor";
import {WorkflowForm} from "@/components/admin/cms-forms";
import {Card,CardHeader,CardTitle,CardContent} from "@/components/ui/card";
import {ErrorState} from "@/components/admin/states";
type Material={expected_fingerprint:string;data:{title:string;summary?:string;blocks:Block[];seo_title?:string;seo_description?:string}};
export default async function Release({params}:{params:Promise<{id:string}>}){
 const staff=await requireStaff();const {id}=await params;
 const reviewer=hasPermission(staff,"publishing.review"),withdrawer=hasPermission(staff,"publishing.withdraw"),publisher=hasPermission(staff,"cms.publish");if(!uuid.test(id)||!(reviewer||withdrawer||publisher))notFound();
 const c=await catalogue();if(!c)return <ErrorState/>;const r=c.releases.find(x=>x.id===id);if(!r)notFound();
 const material=reviewer&&!r.withdrawn_at&&!r.review_id?await cmsRequest<Material>("review_material",{id,kind:"content"}):null;
 const choices=material?await mediaPicker():null;
 return <div className="min-w-0 space-y-6 [overflow-wrap:anywhere]"><Link className="text-sm text-primary underline" href="/admin/pages">Back to CMS</Link><h1 className="text-3xl font-semibold">{r.title}</h1>
 <Progress status="approved" release={r}/>
 <section className="rounded-xl bg-card p-4 sm:p-6">
 <h2 className="text-lg font-semibold">Release schedule</h2>
 <dl className="mt-4 grid gap-4 text-sm sm:grid-cols-3">
 <div><dt className="text-muted-foreground">Page</dt><dd className="mt-1 font-medium">{r.route??r.slug}</dd></div>
 <div><dt className="text-muted-foreground">Starts</dt><dd className="mt-1 tabular-nums"><time dateTime={r.effective_at}>{formatSchedule(r.effective_at)}</time></dd></div>
 <div><dt className="text-muted-foreground">Expires</dt><dd className="mt-1 tabular-nums">{r.expires_at?<time dateTime={r.expires_at}>{formatSchedule(r.expires_at)}</time>:"No expiry"}</dd></div></dl>
 <p className="mt-4 border-t pt-3 text-sm text-muted-foreground">Times shown in Uganda time (EAT). Public visibility also depends on the schedule and media eligibility.</p></section>
 {material&&<div className="grid min-w-0 items-start gap-6 xl:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)]"><Preview stage={releaseLabel(r)} title={material.data.title} summary={material.data.summary} blocks={material.data.blocks}/><Card className="min-w-0 rounded-xl border-0 shadow-none"><CardHeader><CardTitle>Independent release review</CardTitle></CardHeader><CardContent className="space-y-3"><p className="text-sm">SEO: {material.data.seo_title??"—"} · {material.data.seo_description??"—"}</p><p className="break-all text-xs">Release fingerprint · {material.expected_fingerprint}</p>{material.data.blocks.some(b=>b.publication_id&&!choices?.some(x=>x.id===b.publication_id&&x.previewable))?<p className="text-sm">One or more media references cannot be inspected in this interface. Approval withheld.</p>:<WorkflowForm operation="review_release" id={id} fingerprint={material.expected_fingerprint} label="Approve exact reviewed release"/>}</CardContent></Card></div>}
 {reviewer&&!material&&!r.review_id&&!r.withdrawn_at&&<ErrorState/>}
 {publisher&&!r.withdrawn_at&&<Card><CardContent className="p-5"><WorkflowForm operation="withdraw_content" id={id} label="Withdraw release"><p className="text-sm">Withdrawal is permanent for this release.</p><label className="flex gap-2 text-sm"><input type="checkbox" required/>Confirm withdrawal</label></WorkflowForm></CardContent></Card>}
 {withdrawer&&r.review_id&&!r.review_withdrawn_at&&<Card><CardContent className="p-5"><WorkflowForm operation="withdraw_review" id={r.review_id} label="Withdraw independent review"><label className="flex gap-2 text-sm"><input type="checkbox" required/>Confirm withdrawal</label></WorkflowForm></CardContent></Card>}</div>;
}
