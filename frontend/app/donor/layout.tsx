import {MotionLink as Link} from "@/components/ui/motion-link";
import {Brand} from "@/components/brand";
import {ThemeToggle} from "@/components/theme";
import type {Metadata} from "next";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Donor portal",robots:{index:false,follow:false}};
export default function Layout({children}:{children:React.ReactNode}){return <div className="min-h-screen"><header className="border-b bg-card"><div className="container-shell flex flex-wrap items-center justify-between gap-3 py-4"><Brand/><div className="flex items-center gap-3"><Link href="/" prefetch={false} className="text-sm text-primary underline">Public website</Link><ThemeToggle/></div></div></header><main id="main-content" tabIndex={-1} className="container-shell py-8 md:py-12">{children}</main><footer className="container-shell py-8 text-xs text-muted-foreground">Development preview · No live payments · Do not enter real personal data</footer></div>;}
