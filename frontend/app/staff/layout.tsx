import {MotionLink as Link} from "@/components/ui/motion-link";
import {Brand} from "@/components/brand";
import {ThemeToggle} from "@/components/theme";
import type {Metadata} from "next";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Staff access",robots:{index:false,follow:false}};
export default function StaffLayout({children}:{children:React.ReactNode}){
 return <div className="min-h-screen"><header className="border-b bg-card"><div className="container-shell flex min-h-20 items-center justify-between gap-3"><Brand/><ThemeToggle/></div></header><main id="main-content" tabIndex={-1} className="container-shell flex justify-center py-12 sm:py-20">{children}</main><footer className="container-shell pb-8 text-center text-sm text-muted-foreground"><Link href="/" className="hover:underline">Return to public website</Link> · Development environment</footer></div>;
}
