"use client";
import {useEffect,useRef} from "react";
import {usePathname} from "next/navigation";
import {Menu} from "lucide-react";
import {MotionLink as Link} from "@/components/ui/motion-link";
export function MobilePublicNav({links}:{links:{label:string;href:string}[]}){
 const details=useRef<HTMLDetailsElement>(null),summary=useRef<HTMLElement>(null),path=usePathname();
 useEffect(()=>{if(details.current)details.current.open=false;},[path]);
 useEffect(()=>{const m=window.matchMedia("(min-width:1280px)");const close=()=>{if(m.matches&&details.current)details.current.open=false;};m.addEventListener("change",close);return()=>m.removeEventListener("change",close);},[]);
 return <details ref={details} className="hfrf-disclosure relative xl:hidden" onKeyDown={e=>{if(e.key==="Escape"&&details.current?.open){e.preventDefault();details.current.open=false;summary.current?.focus();}}}>
 <summary ref={summary} className="flex size-11 cursor-pointer list-none items-center justify-center rounded-lg border" aria-label="Open navigation"><Menu size={19} className="hfrf-menu-icon" aria-hidden="true"/></summary>
 <nav aria-label="Mobile navigation" className="hfrf-menu-panel absolute right-0 top-12 z-30 w-[min(16rem,80vw)] max-h-[70vh] overflow-y-auto space-y-1 rounded-xl border bg-card p-3 shadow-xl">
 {[...links,{label:"Donor portal",href:"/donor"},{label:"Staff workspace",href:"/admin"}].map((l,i)=><Link key={i} prefetch={false} href={l.href} aria-current={l.href===path?"page":undefined} className="flex min-h-11 items-center rounded-md px-3 py-2 text-sm break-words hover:bg-accent">{l.label}</Link>)}
 </nav></details>;
}
