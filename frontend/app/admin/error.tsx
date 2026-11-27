"use client";
import {ErrorState} from "@/components/admin/states";
import {Button} from "@/components/ui/button";
export default function ErrorPage({reset}:{error:Error&{digest?:string};reset:()=>void}){return <ErrorState><Button variant="outline" className="mt-3" onClick={reset}>Retry</Button></ErrorState>;}
