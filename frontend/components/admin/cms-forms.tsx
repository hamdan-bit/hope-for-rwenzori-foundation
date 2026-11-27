"use client";
import {useActionState,useState} from "react";
import {createDraft,workflow,type State} from "@/app/admin/cms/actions";
import {Button} from "@/components/ui/button";
import {Field,Input,Select,Textarea} from "@/components/ui/form-fields";
import type {Kind} from "@/lib/cms-model";
export function ActionError({state}:{state:State}){return state.error?<p role="alert" className="rounded-lg border border-gold/60 p-3 text-sm">{state.error}</p>:null;}
export function NewDraft({kind:initial="page",home=false,entryId}:{kind?:Kind;home?:boolean;entryId?:string}){
 const [state,action,pending]=useActionState(createDraft,{});const [kind,setKind]=useState<Kind>(initial);
 return <form action={action} className="space-y-3"><input type="hidden" name="kind" value={kind}/>{entryId?<input type="hidden" name="entry_id" value={entryId}/>:home?<><input type="hidden" name="slug" value="home"/><input type="hidden" name="route" value="/"/></>:<><Field id="new-kind" label="Content type"><Select id="new-kind" value={kind} onChange={e=>setKind(e.target.value as Kind)}>{["page","article","news","story","menu"].map(k=><option key={k}>{k}</option>)}</Select></Field><Field id="new-slug" label="URL slug / menu key"><Input id="new-slug" name="slug" required maxLength={120} pattern="[a-z0-9]+(-[a-z0-9]+)*" placeholder={kind==="menu"?"main":"about-us"}/></Field>{kind==="page"&&<Field id="new-route" label="Page route"><Input id="new-route" name="route" required maxLength={240} placeholder="/about-us"/></Field>}</>}
 <Field id="new-title" label="Title"><Input id="new-title" name="title" required maxLength={250}/></Field><ActionError state={state}/><Button type="submit" disabled={pending}>{pending?"Creating…":"Create draft"}</Button></form>;
}
export function WorkflowForm({operation,id,label,fingerprint,children}:{operation:string;id:string;label:string;fingerprint?:string;children?:React.ReactNode}){
 const [state,action,pending]=useActionState(workflow,{});
 return <form action={action} className="space-y-3"><input type="hidden" name="operation" value={operation}/><input type="hidden" name="id" value={id}/>{fingerprint&&<input type="hidden" name="fingerprint" value={fingerprint}/>}
 {operation==="review_draft"&&<><Field id="decision" label="Decision"><Select id="decision" name="decision"><option value="approved">Approve</option><option value="rejected">Reject</option></Select></Field><Field id="note" label="Review note (required when rejecting)"><Textarea id="note" name="note" maxLength={2000}/></Field></>}
 {operation==="publish_content"&&<><p className="text-sm text-muted-foreground">All times are UTC. Leave start blank for immediate eligibility after independent release review.</p><Field id="effective_at" label="Effective date and time (UTC)"><Input id="effective_at" name="effective_at" type="datetime-local"/></Field><Field id="expires_at" label="Expiry (optional, UTC)"><Input id="expires_at" name="expires_at" type="datetime-local"/></Field></>}
 {operation==="review_release"&&<label className="flex items-start gap-2 text-sm"><input type="checkbox" name="confirmed" value="yes" required/>I inspected this exact release, including text, links and media safeguarding.</label>}
 {children}<ActionError state={state}/><Button type="submit" variant={operation.startsWith("withdraw")?"outline":"default"} disabled={pending}>{pending?"Processing…":label}</Button></form>;
}
