import {redirect} from "next/navigation";
import {ShieldCheck} from "lucide-react";
import {Card,CardHeader,CardDescription,CardContent} from "@/components/ui/card";
import {LoginForm} from "@/components/staff-forms";
import {staffSession} from "@/lib/staff-auth";
export default async function Login({searchParams}:{searchParams:Promise<{logout?:string}>}){
 const s=await staffSession();if(s.status==="ready")redirect("/admin");if(s.status==="mfa_required")redirect("/staff/mfa");
 const {logout}=await searchParams;
 return <Card className="w-full max-w-md"><CardHeader><ShieldCheck className="mb-3 text-primary" size={32}/><h1 className="text-2xl font-semibold tracking-tight">Staff sign in</h1><CardDescription>Authorized foundation personnel only. Multi-factor authentication is required.</CardDescription></CardHeader><CardContent className="space-y-4">
 {logout==="1"&&<p role="status" className="text-sm">Signed out.</p>}{logout==="local"&&<p role="status" className="text-sm">Local session cleared. Server revocation could not be confirmed.</p>}
 {s.status==="unavailable"&&<p role="status" className="text-sm text-muted-foreground">The authentication service is unavailable. Please try again later.</p>}
 {s.status==="denied"&&<p role="alert" className="text-sm">This account is not authorized for the staff workspace.</p>}
 <LoginForm/><p className="text-xs text-muted-foreground">No public staff registration. For access or password recovery, contact the foundation administrator.</p></CardContent></Card>
}
