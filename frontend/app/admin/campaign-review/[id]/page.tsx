import {notFound} from "next/navigation";
import Link from "next/link";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {campaignCatalogue,mediaPicker} from "@/lib/media-campaign";
import {cmsRequest} from "@/lib/cms";
import {uuid} from "@/lib/cms-model";
import {ApprovedImage} from "@/components/admin/media-fields";
import {ActionForm} from "@/components/admin/media-workspace";
import {Card,CardHeader,CardTitle,CardContent} from "@/components/ui/card";
import {ErrorState} from "@/components/admin/states";
export default async function Review({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{kind?:string;stage?:string}>}){
 const staff=await requireStaff(),{id}=await params,{kind,stage}=await searchParams;
 if(!uuid.test(id)||!["campaign","slide"].includes(kind??"")||!["approval","release"].includes(stage??"")||!hasPermission(staff,stage==="approval"?"fundraising.publish":"publishing.review"))notFound();
 const c=await campaignCatalogue();if(!c)return <ErrorState/>;const row=kind==="campaign"?c.versions.find(v=>v.id===id):c.slides.find(s=>s.id===id);if(!row||(stage==="approval"&&(row.own||row.state!=="draft"))||(stage==="release"&&row.state!=="published"))notFound();
 const material=stage==="release"?await cmsRequest<{data:Record<string,unknown>;expected_fingerprint:string}>("f005_release_material",{id,kind}):null;
 if(stage==="release"&&!material)return <ErrorState/>;
 const data=material?.data??row as unknown as Record<string,unknown>;
 const images=[data.cover_publication_id,data.desktop_publication_id,data.mobile_publication_id].filter((x):x is string=>typeof x==="string"&&uuid.test(x));
 const choices=await mediaPicker();const previewable=images.every(id=>choices?.some(x=>x.id===id&&x.previewable));
 const fp=material?.expected_fingerprint??row.fingerprint;
 return <div className="space-y-5"><Link className="text-primary underline" href={kind==="slide"?"/admin/sliders":"/admin/campaigns"}>Back</Link><h1 className="text-3xl font-semibold">Independent {stage==="release"?"release":"content"} review</h1><Card><CardHeader><CardTitle>Exact material for inspection</CardTitle></CardHeader><CardContent className="space-y-3"><dl className="space-y-2">{Object.entries(data).filter(([k])=>!["id","own","fingerprint","review_id","reviewed"].includes(k)).map(([k,v])=><div key={k}><dt className="text-xs font-semibold text-muted-foreground">{k.replaceAll("_"," ")}</dt><dd className="whitespace-pre-wrap break-all text-sm">{Array.isArray(v)?v.join("\n"):String(v??"—")}</dd></div>)}</dl>{images.map(x=><ApprovedImage key={x} id={x}/>)}<p className="break-all text-xs">Fingerprint: {fp}</p>{previewable?<ActionForm operation={stage==="release"?"review_release":kind==="slide"?"f005_approve_slide":"f005_approve_version"} id={id} fingerprint={fp} label="Approve exact material"><input type="hidden" name="kind" value={kind}/><label className="flex gap-2 text-sm"><input type="checkbox" name="confirmed" value="yes" required/>I inspected all material, including images, consent and schedule. Do not approve if any image is unavailable.</label></ActionForm>:<p className="text-sm">Approval withheld: one or more images are not eligible for this preview.</p>}</CardContent></Card></div>;
}
