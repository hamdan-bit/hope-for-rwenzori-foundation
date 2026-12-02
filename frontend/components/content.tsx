import {MotionLink as Link} from "@/components/ui/motion-link";
import { ArrowUpRight, FileText, Info } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Card,CardContent,CardHeader,CardTitle,CardDescription } from "@/components/ui/card";
import { mediaUrl, type Block,type Content,type Campaign,type Result } from "@/lib/gateway";
import {minorLabel,progressPercent} from "@/lib/public-model";
import { safeHref } from "@/lib/links";
export function Empty({result,label}:{result:Result<unknown>;label:string}){return <div role="status" className="flex items-start gap-3 rounded-xl border border-dashed bg-card p-6 text-sm text-muted-foreground"><Info className="mt-0.5 shrink-0" size={18}/><span>{result.status==="unavailable"?"The content service could not be reached. Please try again later.":"No approved "+label+" are available yet."}</span></div>;}
export function SectionTitle({kicker,title,description}:{kicker:string;title:string;description?:string}){return <div className="hfrf-section-title mb-7 max-w-2xl"><p className="eyebrow">{kicker}</p><h2 className="display hfrf-section-heading mt-2 break-words">{title}</h2>{description&&<p className="mt-3 text-muted-foreground">{description}</p>}</div>;}
export function Blocks({blocks=[]}:{blocks?:Block[]}){
 return <div className="space-y-8">{[...blocks].sort((a,b)=>a.position-b.position).map((b,i)=>{
  const href=safeHref(b.link_url);const media=mediaUrl(b.publication_id);
  if(!["text","heading","image","video","document","hero","slider_slide","cta","quote","nav_link"].includes(b.kind))return null;
  return <section key={i} className="hfrf-scroll-reveal hfrf-cms-block space-y-4">
   {b.heading&&<h2 className="display text-3xl">{b.heading}</h2>}
   {b.body&&<p className="whitespace-pre-wrap break-words text-muted-foreground">{b.body}</p>}
   {media&&["image","hero","slider_slide"].includes(b.kind)&&<img src={media} alt={b.alt_text||""} loading="lazy" decoding="async" className="max-h-[520px] w-full rounded-xl object-contain"/>}
   {media&&b.kind==="video"&&<video controls preload="none" aria-label={b.heading||"Approved video"} className="w-full rounded-xl" src={media}/>}
   {media&&b.kind==="document"&&<Button variant="outline" asChild><a href={media}><FileText size={17}/> Download document</a></Button>}
   {href&&b.link_label&&<Button asChild variant="outline"><Link prefetch={false} href={href}>{b.link_label}<ArrowUpRight size={15}/></Link></Button>}
  </section>;
 })}</div>
}
export function ContentCards({items}:{items:Content[]}){return <div className="hfrf-scroll-reveal hfrf-content-grid">{items.map((item,i)=>{const href=safeHref(item.route);return <Card key={i} className="hfrf-public-card hfrf-interactive-card"><CardHeader><CardTitle className="hfrf-public-card-title break-words">{item.title}</CardTitle><CardDescription className="whitespace-pre-wrap break-words">{item.summary||"Approved foundation content"}</CardDescription></CardHeader><CardContent className="mt-auto">{href&&<Link prefetch={false} href={href} className="hfrf-public-text-link text-sm font-semibold text-primary">Read {item.title} <ArrowUpRight size={16} aria-hidden="true"/></Link>}</CardContent></Card>})}</div>}
export function CampaignCards({items}:{items:Campaign[]}){return <div className="hfrf-scroll-reveal hfrf-content-grid">{items.map((c,i)=><Card key={i} className="hfrf-public-card hfrf-interactive-card overflow-hidden">{mediaUrl(c.cover_publication_id)&&<img src={mediaUrl(c.cover_publication_id)} alt="" loading="lazy" decoding="async" className="hfrf-campaign-image w-full object-cover"/>}<CardHeader><CardTitle className="hfrf-public-card-title break-words">{c.title}</CardTitle><CardDescription className="whitespace-pre-wrap break-words">{c.summary}</CardDescription></CardHeader><CardContent className="mt-auto"><Link className="hfrf-public-text-link font-semibold text-primary" href={"/campaigns/"+encodeURIComponent(c.slug)}>View campaign <ArrowUpRight size={16} aria-hidden="true"/></Link><CampaignProgress campaign={c}/><p className="mt-2 text-xs text-muted-foreground">Online donations not available in development.</p></CardContent></Card>)}</div>}

export function CampaignProgress({campaign:c}:{campaign:Campaign}){const raised=minorLabel(c.raised_minor,c.minor_unit,c.currency),target=minorLabel(c.target_minor,c.minor_unit,c.currency),p=progressPercent(c.raised_minor,c.target_minor);if(!c.progress_available||!raised)return <p className="mt-3 text-sm text-muted-foreground">Verified progress unavailable.</p>;return <div className="hfrf-campaign-progress mt-3 space-y-1 text-sm"><p className="font-semibold">{raised} net confirmed</p>{target&&<p className="text-muted-foreground">Target: {target}</p>}{p!==null&&<><progress aria-label="Share of fundraising target achieved (capped at 100 percent)" max={100} value={p} className="h-3 w-full accent-primary"/><p>{p>=100?"Target reached":p+"% of target"}</p></>}</div>;}
