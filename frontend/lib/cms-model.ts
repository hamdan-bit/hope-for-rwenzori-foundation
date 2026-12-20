export type Kind="page"|"news"|"article"|"story"|"menu";
export type BlockKind="heading"|"text"|"hero"|"image"|"video"|"document"|"cta"|"nav_link"|"slider_slide"|"quote";
export type Block={position:number;kind:BlockKind;heading:string|null;body:string|null;link_label:string|null;link_url:string|null;publication_id:string|null;alt_text:string|null};
export type Revision={id:string;entry_id:string;title:string;summary:string|null;seo_title:string|null;seo_description:string|null;status:string;version_no:number;updated_at:string;review_note?:string|null};
export type RevisionRow={id:string;entry_id:string;title:string;kind:Kind;slug:string;route:string|null;status:string;version_no:number;updated_at:string;own:boolean;owns_entry:boolean};
export type ReleaseRow={id:string;revision_id:string;kind:Kind;route:string|null;slug:string;title:string;effective_at:string;expires_at:string|null;withdrawn_at:string|null;review_id:string|null;review_withdrawn_at:string|null;reviewed:boolean};
export type Catalogue={revisions:RevisionRow[];releases:ReleaseRow[]};
export type Detail={revision:Revision;blocks:Block[]};
export const kinds:BlockKind[]=["heading","text","hero","image","video","document","cta","nav_link","slider_slide","quote"];
export function blank(kind:BlockKind):Block{return {position:0,kind,heading:null,body:null,link_label:null,link_url:null,publication_id:null,alt_text:null};}
export function move<T>(items:T[],from:number,to:number):T[]{if(from<0||to<0||from>=items.length||to>=items.length||from===to)return items;const copy=[...items];const [item]=copy.splice(from,1);copy.splice(to,0,item);return copy;}
export const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function routeFor(kind:Kind,slug:string,route:string){return kind==="menu"?null:kind==="page"?route:("/"+(kind==="article"?"articles":kind==="story"?"stories":"news")+"/"+slug);}
export function fields(kind:BlockKind){return {heading:!["nav_link"].includes(kind),body:["text","quote","hero","slider_slide","image","video","document","cta"].includes(kind),link:["hero","slider_slide","cta","nav_link"].includes(kind),media:["hero","slider_slide","image","video","document"].includes(kind),alt:["hero","slider_slide","image"].includes(kind)};}
export function normalizeBlocks(blocks:Block[]):Block[]{return blocks.map((b,position)=>{const f=fields(b.kind);const str=(v:unknown)=>typeof v==="string"&&v.trim()?v.trim():null;return {position,kind:b.kind,heading:f.heading?str(b.heading):null,body:f.body?str(b.body):null,link_label:f.link?str(b.link_label):null,link_url:f.link?str(b.link_url):null,publication_id:f.media?str(b.publication_id):null,alt_text:f.alt&&b.publication_id?str(b.alt_text):null};});}

export function releaseLabel(r: ReleaseRow) {
  if (r.withdrawn_at) return "Release withdrawn";
  if (r.review_withdrawn_at) return "Review withdrawn";
  if (r.reviewed) return "Release reviewed";
  return r.review_id ? "Review out of date" : "Awaiting release review";
}

export function editorialStage(status: string, release?: ReleaseRow) {
  if (release) return {step: 3, label: releaseLabel(release)};
  switch (status) {
    case "draft": return {step: 0, label: "Draft"};
    case "in_review": return {step: 1, label: "In review"};
    case "rejected": return {step: 1, label: "Rejected"};
    case "approved": return {step: 2, label: "Content approved"};
    default: return {step: -1, label: status.replaceAll("_", " ")};
  }
}

export function formatSchedule(value: string) {
  const date = new Date(value);
  if (!Number.isFinite(date.getTime())) return "Time unavailable";
  return new Intl.DateTimeFormat("en-GB", {
    day: "numeric", month: "short", year: "numeric",
    hour: "2-digit", minute: "2-digit", timeZone: "Africa/Kampala",
  }).format(date) + " EAT";
}
