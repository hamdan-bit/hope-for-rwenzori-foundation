import {MotionLink as Link} from "@/components/ui/motion-link";
export function Brand({compact=false}:{compact?:boolean}){
 return <Link href="/" className="flex min-w-0 items-center gap-3 no-underline" aria-label={compact?"Hope for Rwenzori MIS workspace home":"Hope for Rwenzori Foundation home"}>
 <span className="grid size-10 shrink-0 place-items-center rounded-xl border border-primary/30 bg-primary/10 text-primary" aria-hidden="true"><svg viewBox="0 0 40 40" width="28" height="28" fill="none"><path d="M3 30L15 13l7 9 5-8 10 16H3Z" stroke="currentColor" strokeWidth="2" strokeLinejoin="round"/><path d="M15 13l2-5 4 5" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/><circle cx="28" cy="8" r="3" fill="currentColor"/></svg></span>
 <span className="min-w-0 text-sm font-bold leading-tight">Hope for Rwenzori{" "}<span className="block text-[11px] font-medium uppercase tracking-[.17em] text-muted-foreground">{compact?"MIS workspace":"Foundation"}</span></span>
 </Link>;
}
