import Link from "next/link";
import { notFound } from "next/navigation";
import { LockKeyhole } from "lucide-react";
import { Card,CardContent,CardHeader,CardTitle,CardDescription } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { workspace } from "@/lib/workspaces";
export default async function Module({params}:{params:Promise<{module:string}>}){
 const {module}=await params;const w=workspace(module);if(!w)notFound();
 return <><p className="eyebrow">{w.group}</p><h1 className="mt-3 text-3xl font-semibold tracking-tight">{w.label}</h1><p className="mt-2 text-sm text-muted-foreground">Administrative module foundation.</p><Card className="mt-7"><CardHeader><CardTitle className="flex items-center gap-2"><LockKeyhole size={18}/> Authorized workspace pending</CardTitle><CardDescription>No operational records are exposed here.</CardDescription></CardHeader><CardContent><p className="mb-5 max-w-xl text-sm text-muted-foreground">This route is reserved for the {w.label.toLowerCase()} workspace. Staff authentication, MFA, permission-aware actions and the module’s data services must be connected before real records can be displayed or edited.</p><Button asChild variant="outline"><Link href="/admin">Return to overview</Link></Button></CardContent></Card></>
}
