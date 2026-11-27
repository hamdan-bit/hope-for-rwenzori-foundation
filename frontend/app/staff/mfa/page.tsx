import {redirect} from "next/navigation";
import {ShieldCheck} from "lucide-react";
import {Card,CardHeader,CardTitle,CardDescription,CardContent} from "@/components/ui/card";
import {MfaForm} from "@/components/staff-forms";
import {staffSession} from "@/lib/staff-auth";
export default async function Mfa(){
 const s=await staffSession();if(s.status==="ready")redirect("/admin");if(s.status!=="mfa_required")redirect("/staff/login");
 return <Card className="w-full max-w-md"><CardHeader><ShieldCheck className="mb-3 text-primary" size={32}/><CardTitle className="text-2xl">Multi-factor authentication</CardTitle><CardDescription>Verify your identity using a time-based authenticator app. If this is your first sign-in, set up the app using the provided secret.</CardDescription></CardHeader><CardContent><MfaForm/></CardContent></Card>
}
