import type {ComponentProps,ReactNode} from "react";
import {cn} from "@/lib/utils";
import "./semantic-controls.css";
const field="min-h-11 w-full min-w-0 rounded-lg border border-border bg-background px-3 py-2 text-sm text-foreground placeholder:text-muted-foreground focus-visible:outline-2 focus-visible:outline-ring disabled:opacity-60";
export function Input({className,...p}:ComponentProps<"input">){return <input className={cn(field,className)} {...p}/>;}
export function Select({className,nativePopup=false,...p}:ComponentProps<"select">&{nativePopup?:boolean}){return <select className={cn(field,nativePopup?"hfrf-native-select":"hfrf-select",className)} {...p}/>;}
export function Textarea({className,...p}:ComponentProps<"textarea">){return <textarea className={cn(field,"min-h-28 resize-y",className)} {...p}/>;}
export function Field({id,label,help,error,children}:{id:string;label:string;help?:string;error?:string;children:ReactNode}){return <div className="min-w-0 space-y-1.5"><label htmlFor={id} className="block text-sm font-semibold">{label}</label>{children}{help&&<p id={id+"-help"} className="text-xs text-muted-foreground">{help}</p>}{error&&<p id={id+"-error"} role="alert" className="text-sm text-red-700 dark:text-red-300">{error}</p>}</div>;}
