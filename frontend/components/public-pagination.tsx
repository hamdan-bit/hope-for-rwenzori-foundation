import {MotionLink as Link} from "@/components/ui/motion-link";
import type {Content,Campaign,Result} from "@/lib/gateway";
export function More({items,path,limit=20}:{items:(Content|Campaign)[];path:string;limit?:number}){const last=items[items.length-1];const cursor=last&&("route" in last?last.route:last.slug);return items.length===limit&&cursor?<Link prefetch={false} href={path+"?after="+encodeURIComponent(cursor)} className="hfrf-public-text-link mt-6 rounded-lg border px-4 py-3 text-sm font-semibold">Next page →</Link>:null;}
