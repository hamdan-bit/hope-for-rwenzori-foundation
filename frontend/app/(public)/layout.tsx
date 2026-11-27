import { PublicHeader,PublicFooter } from "@/components/public-shell";
import { publicRead, type Content } from "@/lib/gateway";
export default async function PublicLayout({children}:{children:React.ReactNode}){
 const nav=await publicRead<Content>("navigation","main");
 return <><div className="bg-foreground px-4 py-2 text-center text-xs font-medium text-background">Development preview · No live payments or personal data</div><PublicHeader blocks={nav.status==="ok"?nav.data.blocks:undefined}/><main id="main-content">{children}</main><PublicFooter/></>;
}
