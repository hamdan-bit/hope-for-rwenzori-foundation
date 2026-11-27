import Link from "next/link";
import {notFound} from "next/navigation";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {catalogue,cmsRequest} from "@/lib/cms";
import {uuid,type Block} from "@/lib/cms-model";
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
 return <div className="space-y-5"><Link className="text-sm text-primary underline" href="/admin/pages">Back to CMS</Link><h1 className="text-3xl font-semibold">{r.title}</h1><Card><CardHeader><CardTitle>Release schedule</CardTitle></CardHeader><CardContent className="space-y-2 text-sm"><p>{r.route??r.slug}</p><p>Effective: {r.effective_at}</p><p>Expiry: {r.expires_at??"None"}</p><p>{r.withdrawn_at?"Withdrawn":r.reviewed?"Current independent review":"Not currently reviewed"}</p><p>Public eligibility is rechecked by the gateway; a review alone does not establish that a release is live.</p></CardContent></Card>
 {material&&<><Preview title={material.data.title} summary={material.data.summary} blocks={material.data.blocks}/><Card><CardHeader><CardTitle>Independent release review</CardTitle></CardHeader><CardContent className="space-y-3"><p className="text-sm">SEO: {material.data.seo_title??"—"} · {material.data.seo_description??"—"}</p><p className="break-all text-xs">Reviewed fingerprint: {material.expected_fingerprint}</p>{material.data.blocks.some(b=>b.publication_id&&!choices?.some(x=>x.id===b.publication_id&&x.previewable))?<p className="text-sm">One or more media references cannot be inspected in this interface. Approval withheld.</p>:<WorkflowForm operation="review_release" id={id} fingerprint={material.expected_fingerprint} label="Approve exact reviewed release"/>}</CardContent></Card></>}
 {reviewer&&!material&&!r.review_id&&!r.withdrawn_at&&<ErrorState/>}
 {publisher&&!r.withdrawn_at&&<Card><CardContent className="p-5"><WorkflowForm operation="withdraw_content" id={id} label="Withdraw release"><p className="text-sm">Withdrawal is permanent for this release.</p><label className="flex gap-2 text-sm"><input type="checkbox" required/>Confirm withdrawal</label></WorkflowForm></CardContent></Card>}
 {withdrawer&&r.review_id&&!r.review_withdrawn_at&&<Card><CardContent className="p-5"><WorkflowForm operation="withdraw_review" id={r.review_id} label="Withdraw independent review"><label className="flex gap-2 text-sm"><input type="checkbox" required/>Confirm withdrawal</label></WorkflowForm></CardContent></Card>}</div>;
}
