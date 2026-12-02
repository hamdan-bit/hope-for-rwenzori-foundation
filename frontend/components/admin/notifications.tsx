"use client";
import {useActionState} from "react";
import {readNotification} from "@/app/admin/actions";
import {ActionFeedback} from "@/components/ui/action-feedback";
import {Button} from "@/components/ui/button";
import {EmptyState,StatusPill} from "@/components/admin/states";
import type {Notice} from "@/lib/dashboard";
function MarkRead({id}:{id:string}){
 const [state,action,pending]=useActionState(readNotification,{});
 return <form action={action} className="shrink-0"><input type="hidden" name="id" value={id}/><Button type="submit" size="sm" variant="outline" disabled={pending||state.message==="Marked as read."}>{pending?"Updating…":state.message==="Marked as read."?"Read":"Mark read"}</Button>{state.message&&<ActionFeedback message={state.message} kind={state.message==="Marked as read."?"success":"error"} pending={pending}/>}</form>;
}
export function Notifications({items}:{items:Notice[]}){return items.length?<div className="divide-y">{items.map(n=><div key={n.notification_id} className="flex flex-wrap items-start justify-between gap-3 py-4"><div className="min-w-0 flex-1"><div className="flex flex-wrap items-center gap-2"><p className="break-words font-semibold">{n.title}</p><StatusPill status={n.read_at?"read":"unread"}/></div>{n.body&&<p className="mt-1 whitespace-pre-wrap break-words text-sm text-muted-foreground">{n.body}</p>}<p className="mt-1 text-xs text-muted-foreground">{n.created_at.slice(0,10)} · {n.kind.replaceAll("_"," ")}</p></div>{!n.read_at&&<MarkRead id={n.notification_id}/>}</div>)}</div>:<EmptyState title="You're up to date" description="No notifications have been received."/>}
