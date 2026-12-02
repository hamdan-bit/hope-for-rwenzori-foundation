import {MotionLink} from "@/components/ui/motion-link";
import {ChevronRight} from "lucide-react";
export function WorkspaceHeader({group,title,description}:{group:string;title:string;description:string}){
 return <header className="hfrf-workspace-header"><div className="min-w-0"><nav aria-label="Workspace breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-muted-foreground">{title==="Foundation overview"?<span>{group}</span>:<><MotionLink href="/admin" className="inline-flex min-h-11 items-center font-medium text-primary underline-offset-4 hover:underline">Overview</MotionLink><ChevronRight size={15} aria-hidden="true"/><span>{group}</span></>}</nav><h1 className="font-semibold tracking-tight">{title}</h1><p className="max-w-3xl break-words text-sm text-muted-foreground">{description}</p></div></header>;
}
