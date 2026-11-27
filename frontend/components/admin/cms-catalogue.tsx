"use client";
import Link from "next/link";
import {DataTable} from "@/components/admin/data-table";
import {StatusPill} from "@/components/admin/states";
import type {RevisionRow,ReleaseRow} from "@/lib/cms-model";
import {hasPermission,type Staff} from "@/lib/access";
export function RevisionTable({rows,staff}:{rows:RevisionRow[];staff:Staff}){
 return <DataTable label="CMS revisions" rows={rows} rowKey={r=>r.id} status={r=>r.status} searchText={r=>[r.title,r.slug,r.route,r.kind,r.status].join(" ")} columns={[
 {key:"title",label:"Content",render:r=><div><p className="font-semibold">{r.title}</p><p className="text-xs text-muted-foreground">{r.route??r.slug} · {r.kind} · v{r.version_no}</p></div>},{key:"status",label:"Status",render:r=><StatusPill status={r.status}/>},
 {key:"actions",label:"Actions",render:r=><div className="flex flex-wrap gap-3 text-sm text-primary">{r.own&&hasPermission(staff,"cms.edit")&&<Link href={"/admin/cms/"+r.id+"?mode=draft"}>{r.status==="draft"?"Edit":"Inspect history"}</Link>}{!r.own&&r.status==="in_review"&&hasPermission(staff,"cms.review")&&<Link href={"/admin/cms/"+r.id+"?mode=review"}>Review</Link>}{r.status==="approved"&&hasPermission(staff,"cms.publish")&&<Link href={"/admin/cms/"+r.id+"?mode=publish"}>Schedule</Link>}</div>}
 ]}/>;
}
export function ReleaseTable({rows,staff}:{rows:ReleaseRow[];staff:Staff}){
 const status=(r:ReleaseRow)=>r.withdrawn_at?"withdrawn":r.review_withdrawn_at?"review withdrawn":r.reviewed?"review current":"review required";
 return <DataTable label="CMS release records" rows={rows} rowKey={r=>r.id} status={status} searchText={r=>[r.title,r.route,r.slug,status(r)].join(" ")} columns={[{key:"title",label:"Release",render:r=><div><p className="font-semibold">{r.title}</p><p className="text-xs text-muted-foreground">{r.route??r.slug}</p></div>},{key:"effective",label:"Effective (UTC)",render:r=>new Date(r.effective_at).toISOString().slice(0,16).replace("T"," ")},{key:"status",label:"Review",render:r=><StatusPill status={status(r)}/>},{key:"action",label:"Actions",render:r=>(hasPermission(staff,"publishing.review")||hasPermission(staff,"publishing.withdraw")||hasPermission(staff,"cms.publish"))?<Link className="text-primary underline" href={"/admin/cms/releases/"+r.id}>Inspect release</Link>:null}]}/>;
}
