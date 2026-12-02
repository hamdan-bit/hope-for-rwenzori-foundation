"use client";
import {MotionLink as Link} from "@/components/ui/motion-link";
import {usePathname} from "next/navigation";
import {useEffect,useRef,useState} from "react";
import {LayoutDashboard,PanelsTopLeft,Wallet,Users,ChartNoAxesCombined,Settings,Menu,X,ExternalLink,ShieldCheck} from "lucide-react";
import {Brand} from "@/components/brand";
import {ThemeToggle} from "@/components/theme";
import {Button} from "@/components/ui/button";
import {groups,workspace} from "@/lib/workspaces";
import {canAccess,type Staff} from "@/lib/access";
import {logout} from "@/app/staff/actions";
const icons=[LayoutDashboard,PanelsTopLeft,Wallet,Users,ChartNoAxesCombined,Settings];
export function AdminShell({children,staff}:{children:React.ReactNode;staff:Staff}){
 const path=usePathname(),[open,setOpen]=useState(false);
 const drawer=useRef<HTMLDialogElement>(null),opener=useRef<HTMLButtonElement>(null),closer=useRef<HTMLButtonElement>(null);
 const current=path==="/admin"?"overview":path.split("/")[2];
 const currentWorkspace=current?workspace(current):undefined;
 function closeNavigation(){drawer.current?.close();}
 function openNavigation(){const d=drawer.current;if(!d||d.open)return;d.showModal();setOpen(true);closer.current?.focus();}
 useEffect(()=>{
  const desktop=window.matchMedia("(min-width: 1024px)");
  const resize=()=>{if(desktop.matches&&drawer.current?.open)drawer.current.close();};
  desktop.addEventListener("change",resize);
  return()=>desktop.removeEventListener("change",resize);
 },[]);
 function navigation(mobile:boolean){return <>
 <div className="flex h-20 shrink-0 items-center justify-between border-b px-5"><Brand compact/>{mobile&&<Button ref={closer} variant="ghost" size="icon" aria-label="Close navigation" onClick={closeNavigation}><X size={18}/></Button>}</div>
 <nav aria-label="Administrative workspace" className="flex-1 overflow-y-auto px-3 py-4">{groups.map((g,i)=>{const Icon=icons[i];const visible=g.items.filter(([key])=>canAccess(staff,key));if(!visible.length)return null;return <div className="mb-5" key={g.name}><p className="mb-2 flex items-center gap-2 px-3 text-xs font-semibold text-muted-foreground"><Icon size={15}/>{g.name}</p>{visible.map(([key,label])=><Link key={key} href={key==="overview"?"/admin":"/admin/"+key} onClick={mobile?closeNavigation:undefined} aria-current={current===key?"page":undefined} className={current===key?"hfrf-nav-link flex min-h-11 items-center rounded-lg bg-primary px-4 py-2 text-sm font-semibold text-primary-foreground":"hfrf-nav-link flex min-h-11 items-center rounded-lg px-4 py-2 text-sm text-muted-foreground hover:bg-accent hover:text-foreground"}>{label}</Link>)}</div>})}</nav>
 <div className="border-t p-4 text-xs text-muted-foreground"><ShieldCheck size={17} className="mb-2 text-primary"/>Verified staff session · MFA enabled</div></>;}
 return <div className="hfrf-workspace min-h-screen bg-background lg:grid lg:grid-cols-[260px_minmax(0,1fr)]">
 <aside className="hidden lg:sticky lg:top-0 lg:flex lg:h-screen lg:flex-col lg:border-r lg:bg-sidebar">{navigation(false)}</aside>
 <dialog ref={drawer} id="mobile-workspace-navigation" aria-label="Workspace navigation" className="hfrf-modal fixed inset-y-0 left-0 right-auto m-0 h-dvh max-h-none w-[min(85vw,300px)] max-w-none flex-col border-r bg-sidebar p-0 text-foreground open:flex backdrop:bg-black/50" onClose={()=>{setOpen(false);if(opener.current?.getClientRects().length)opener.current.focus();}} onClick={e=>{if(e.target===e.currentTarget){const r=e.currentTarget.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)closeNavigation();}}}>{navigation(true)}</dialog>
 <div className="min-w-0"><header className="sticky top-0 z-20 flex min-h-20 flex-wrap items-center justify-between gap-2 border-b bg-card px-3 py-2 sm:px-8"><div className="flex min-w-0 flex-1 items-center gap-3"><Button ref={opener} size="icon" variant="outline" className="lg:hidden" aria-label="Open workspace navigation" aria-expanded={open} aria-controls="mobile-workspace-navigation" aria-haspopup="dialog" onClick={openNavigation}><Menu size={18}/></Button><div className="min-w-0"><p className="text-xs font-semibold uppercase tracking-wider text-muted-foreground">HFRF-MIS</p><p className="truncate text-sm font-semibold sm:text-base">{currentWorkspace&&canAccess(staff,currentWorkspace.key)?currentWorkspace.label:"Staff workspace"}</p></div></div><div className="flex shrink-0 items-center gap-1 sm:gap-2"><Button asChild variant="outline" className="hidden sm:inline-flex"><Link href="/">Public website <ExternalLink size={14}/></Link></Button><ThemeToggle/><form action={logout}><Button type="submit" variant="outline">Sign out</Button></form></div></header><main id="main-content" tabIndex={-1} className="hfrf-workspace-main mx-auto max-w-[1600px] p-4 sm:p-8"><div className="hfrf-workspace-context mb-6 flex flex-wrap items-center gap-x-3 gap-y-1 rounded-lg border bg-card px-4 py-3 text-sm"><span className="inline-flex items-center gap-2 font-medium"><ShieldCheck size={16} className="text-primary" aria-hidden="true"/>Development workspace</span><span className="min-w-0 break-words text-muted-foreground">{staff.display_name} · Only authorized data is displayed.</span></div>{children}</main></div></div>;
}
