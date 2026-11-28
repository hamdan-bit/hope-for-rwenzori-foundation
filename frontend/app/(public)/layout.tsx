import { PublicHeader,PublicFooter } from "@/components/public-shell";
import { publicRead, type Content } from "@/lib/gateway";
export default async function PublicLayout({children}:{children:React.ReactNode}){
 const [nav,settings]=await Promise.all([publicRead<Content>("navigation","main"),publicRead<Record<string,string>>("site_settings")]);
 return <><div className="bg-foreground px-4 py-2 text-center text-xs font-medium text-background">Development preview · No live payments or personal data</div><PublicHeader blocks={nav.status==="ok"?nav.data.blocks:undefined}/><main id="main-content" tabIndex={-1}>{children}</main><PublicFooter settings={settings.status==="ok"?settings.data:{}}/></>;
}
