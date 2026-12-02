"use client";
import {createContext,useCallback,useContext,useEffect,useState,type ReactNode} from "react";
import {CheckCircle2,AlertCircle,X} from "lucide-react";
import {Button} from "@/components/ui/button";
type Kind="success"|"error";
const ToastContext=createContext<(kind:Kind)=>void>(()=>{});
export function ToastProvider({children}:{children:ReactNode}){
 const [notice,setNotice]=useState<Kind|null>(null);
 const notify=useCallback((kind:Kind)=>setNotice(kind),[]);
 return <ToastContext.Provider value={notify}>{children}{notice&&<aside className="hfrf-toast" data-kind={notice} aria-label="Action feedback">
 {notice==="success"?<CheckCircle2 aria-hidden="true" size={21} className="shrink-0 text-primary"/>:<AlertCircle aria-hidden="true" size={21} className="shrink-0 text-gold"/>}
 <p aria-hidden="true" className="text-sm font-medium">{notice==="success"?"Action completed.":"Action could not be completed. Check the form."}</p>
 <Button type="button" variant="ghost" size="icon" aria-label="Dismiss action feedback" onClick={()=>setNotice(null)}><X size={18} aria-hidden="true"/></Button>
 </aside>}</ToastContext.Provider>;
}
// Keep the actual result inline, announced once, even when the visual toast is dismissed.
// Never put record details, identity information or provider errors in a global toast.
export function ActionFeedback({message,kind,pending=false}:{message?:string;kind:Kind;pending?:boolean}){
 const notify=useContext(ToastContext);
 useEffect(()=>{if(message&&!pending)notify(kind);},[message,kind,pending,notify]);
 return message?<p role={kind==="error"?"alert":"status"} data-kind={kind} className="hfrf-action-feedback mt-2 text-sm">{message}</p>:null;
}
