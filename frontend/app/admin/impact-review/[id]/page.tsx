import {notFound} from "next/navigation";
import Link from "next/link";
import {requireStaff} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {cmsRequest} from "@/lib/cms";
import {uuid} from "@/lib/cms-model";
import {ImpactReviewForm} from "@/components/admin/analytics-workspace";
import {Card,CardHeader,CardTitle,CardContent} from "@/components/ui/card";
import {ErrorState} from "@/components/admin/states";
export default async function Page({params}:{params:Promise<{id:string}>}){
 const staff=await requireStaff(),{id}=await params;if(!uuid.test(id)||!hasPermission(staff,"publishing.review"))notFound();
 const material=await cmsRequest<{data:{value:number;methodology:string;starts_on:string;ends_on:string};expected_fingerprint:string}>("review_material",{id,kind:"impact"});if(!material?.data||!material.expected_fingerprint)return <ErrorState/>;
 return <div className="space-y-5"><Link className="text-primary underline" href="/admin/impact-reports">Back to impact reports</Link><Card><CardHeader><CardTitle>Independent impact release review</CardTitle></CardHeader><CardContent className="space-y-3"><p>Rounded lower bound: {material.data.value}</p><p>Reporting period: {material.data.starts_on} – {material.data.ends_on}</p><p>{material.data.methodology}</p><p className="break-all text-xs">Fingerprint: {material.expected_fingerprint}</p><ImpactReviewForm id={id} fingerprint={material.expected_fingerprint}/></CardContent></Card></div>;
}
