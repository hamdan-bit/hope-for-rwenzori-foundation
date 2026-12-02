import {MotionLink} from "@/components/ui/motion-link";
import {ArrowRight} from "lucide-react";
export function WorkspaceDirectory({groups}:{groups:{name:string;items:string[][]}[]}){
 return groups.length?<div className="hfrf-directory-grid">{groups.map(group=><section key={group.name} className="hfrf-directory-group"><div className="mb-2 flex items-center justify-between gap-2"><h3 className="min-w-0 font-semibold">{group.name}</h3><span className="shrink-0 rounded-full bg-muted px-2 py-1 text-xs text-muted-foreground">{group.items.length}</span></div><ul>{group.items.map(([key,label])=><li key={key}><MotionLink href={"/admin/"+key} className="text-sm"><span className="min-w-0 break-words">{label}</span><ArrowRight size={16} aria-hidden="true" className="shrink-0 text-primary"/></MotionLink></li>)}</ul></section>)}</div>:<p className="text-sm text-muted-foreground">No additional workspaces assigned.</p>;
}
