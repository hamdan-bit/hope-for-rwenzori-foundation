"use client";
import Link,{useLinkStatus} from "next/link";
import type {ComponentProps} from "react";
function PendingIndicator(){
 const {pending}=useLinkStatus();
 return <span className="hfrf-link-indicator" data-pending={pending?"true":"false"} role="status" aria-live="polite">{pending?<><span className="hfrf-spinner" aria-hidden="true"/><span className="sr-only">Loading page</span></>:null}</span>;
}
export function MotionLink({children,...props}:ComponentProps<typeof Link>){
 return <Link {...props}>{children}<PendingIndicator/></Link>;
}
