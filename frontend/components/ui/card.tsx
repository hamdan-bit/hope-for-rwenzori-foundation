import * as React from "react";
import { cn } from "@/lib/utils";
export function Card({className,...props}:React.ComponentProps<"div">){return <div data-slot="card" className={cn("rounded-2xl border border-border bg-card text-card-foreground shadow-sm",className)} {...props}/>;}
export function CardHeader({className,...props}:React.ComponentProps<"div">){return <div className={cn("space-y-1.5 p-6 pb-3",className)} {...props}/>;}
export function CardTitle({className,...props}:React.ComponentProps<"h3">){return <h3 className={cn("font-semibold tracking-tight",className)} {...props}/>;}
export function CardDescription({className,...props}:React.ComponentProps<"p">){return <p className={cn("text-sm text-muted-foreground",className)} {...props}/>;}
export function CardContent({className,...props}:React.ComponentProps<"div">){return <div className={cn("p-6 pt-2",className)} {...props}/>;}
