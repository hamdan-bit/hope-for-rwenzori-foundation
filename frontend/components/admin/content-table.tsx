"use client";
import {DataTable} from "@/components/admin/data-table";
import {StatusPill} from "@/components/admin/states";
import type {ContentRow} from "@/lib/dashboard";
export function ContentTable({rows,totalVisible}:{rows:ContentRow[];totalVisible?:number}){
 return <DataTable label="Authorized content revisions" rows={rows} totalVisible={totalVisible} rowKey={r=>r.id} status={r=>r.status} searchText={r=>[r.title,r.kind,r.relationship,r.status].join(" ")} columns={[
 {key:"title",label:"Content",render:r=><div><p className="font-semibold">{r.title}</p><p className="text-xs capitalize text-muted-foreground">{r.kind} · v{r.version_no}</p></div>},
 {key:"status",label:"Status",render:r=><StatusPill status={r.status}/>},
 {key:"relation",label:"Access",render:r=>r.relationship},
 {key:"updated",label:"Updated (UTC)",render:r=>r.updated_at.slice(0,10)}
 ]}/>;
}
