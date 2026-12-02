"use client";
import {useRef,useState} from "react";
import type {FormEvent} from "react";
import {createClient} from "@supabase/supabase-js";
import {recipientPassword,recipientBind} from "@/app/staff/provisioning/actions";
import {Input,Select} from "@/components/ui/form-fields";
import {Button} from "@/components/ui/button";
const hex=(bytes:Uint8Array)=>Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
const unavailable="Request unavailable. Ask the independent reviewer to check your supervised enrollment.";
export function RecipientProvisioning({publishableKey}:{publishableKey:string}){
 const [requestId,setRequestId]=useState(""),[kind,setKind]=useState("activation"),[token,setToken]=useState(""),[digest,setDigest]=useState(""),[stage,setStage]=useState<"setup"|"login"|"mfa"|"done">("setup"),[message,setMessage]=useState(""),[busy,setBusy]=useState(false),[factorId,setFactorId]=useState(""),[factorSecret,setFactorSecret]=useState("");
 const clientRef=useRef<ReturnType<typeof createClient>|null>(null);
 function client(){return clientRef.current??(clientRef.current=createClient("https://svcyongnjgfzvgygsuhv.supabase.co",publishableKey,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}}));}
 async function generate(){
  if(busy||token)return;
  try{const raw=hex(crypto.getRandomValues(new Uint8Array(32)));const d=hex(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(raw))));setToken(raw);setDigest(d);setMessage("Show only the digest to the independent reviewer in person.");}catch{setMessage(unavailable);}
 }
 async function setup(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy||!token)return;
  const form=e.currentTarget,f=new FormData(form),password=String(f.get("password")||"");
  if(password!==f.get("confirmation")){setMessage("Passwords must match.");return;}
  setBusy(true);setMessage("");
  try{const ok=await recipientPassword(requestId,kind,token,password);form.reset();setToken("");setDigest("");if(ok){setStage(kind==="activation"?"login":"done");setMessage(kind==="activation"?"Password established. Sign in to complete MFA.":"Password reset. Sign in through staff login with your existing authenticator.");}else setMessage(unavailable);}catch{form.reset();setToken("");setDigest("");setMessage(unavailable);}finally{setBusy(false);}
 }
 async function login(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const form=e.currentTarget,f=new FormData(form);setBusy(true);setMessage("");
  try{const c=client();const r=await c.auth.signInWithPassword({email:String(f.get("email")||""),password:String(f.get("password")||"")});form.reset();if(r.error||!r.data.session)throw Error("Login denied");
   const factors=await c.auth.mfa.listFactors();if(factors.error)throw Error("MFA unavailable");
   const existing=factors.data.totp.find(x=>x.status==="verified");
   if(existing){setFactorId(existing.id);setFactorSecret("");}
   else{const enrolled=await c.auth.mfa.enroll({factorType:"totp",friendlyName:"Staff authenticator"});if(enrolled.error||!enrolled.data)throw Error("MFA unavailable");setFactorId(enrolled.data.id);setFactorSecret(enrolled.data.totp.secret);}
   setStage("mfa");
  }catch{form.reset();setMessage(unavailable);}finally{setBusy(false);}
 }
 async function verify(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy)return;const form=e.currentTarget,f=new FormData(form);setBusy(true);setMessage("");
  try{const c=client();const challenge=await c.auth.mfa.challenge({factorId});if(challenge.error)throw Error("MFA unavailable");const r=await c.auth.mfa.verify({factorId,challengeId:challenge.data.id,code:String(f.get("code")||"")});form.reset();if(r.error||!r.data.access_token)throw Error("MFA denied");
   if(!await recipientBind(requestId,r.data.access_token))throw Error("Binding denied");
   // Keep the in-memory session alive for independent approval. No persistence,
   // no cookies and no automatic refresh. Do not sign out before review.
   setFactorSecret("");setStage("done");setMessage("Recipient session bound. Keep this page open until the independent reviewer approves. Then use staff sign-in with your password and authenticator.");
  }catch{form.reset();setMessage(unavailable);}finally{setBusy(false);}
 }
 return <div className="space-y-4">
 <p className="text-sm text-muted-foreground">For in-person, independently verified enrollment only. Never share your password, private secret or authenticator key.</p>
 {stage==="setup"&&<><label className="block text-sm">Approved request reference<Input required value={requestId} onChange={e=>setRequestId(e.target.value)} disabled={busy||!!token} autoComplete="off" maxLength={36}/></label><label className="block text-sm">Purpose<Select value={kind} onChange={e=>setKind(e.target.value)} disabled={busy||!!token}><option value="activation">Initial activation</option><option value="recovery">Password recovery</option></Select></label>
 <Button type="button" disabled={busy||!!token||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(requestId)} onClick={generate}>Generate private enrollment secret</Button>
 {digest&&<div className="space-y-2"><p className="text-sm">Give the following digest to the independent reviewer. Your private secret stays in this page.</p><p className="break-all font-mono text-sm">{digest}</p><form onSubmit={setup} className="space-y-3" autoComplete="off"><label className="block text-sm">New password<Input name="password" type="password" autoComplete="new-password" minLength={15} maxLength={72} required/></label><label className="block text-sm">Confirm password<Input name="confirmation" type="password" autoComplete="new-password" minLength={15} maxLength={72} required/></label><Button disabled={busy} type="submit">Establish password after reviewer confirmation</Button></form></div>}</>}
 {stage==="login"&&<form onSubmit={login} className="space-y-3"><label className="block text-sm">Verified staff email<Input name="email" type="email" autoComplete="username" required/></label><label className="block text-sm">Password<Input name="password" type="password" autoComplete="current-password" required/></label><Button disabled={busy} type="submit">Sign in for MFA</Button></form>}
 {stage==="mfa"&&<form onSubmit={verify} className="space-y-3">{factorSecret&&<><p className="text-sm">Add this setup key manually to your authenticator using time-based six-digit codes. Do not share it.</p><p className="break-all font-mono text-sm">{factorSecret}</p></>}<label className="block text-sm">Authenticator code<Input name="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} required/></label><Button disabled={busy} type="submit">Verify and bind recipient session</Button></form>}
 {stage==="done"&&<a className="underline text-sm" href="/staff/login">Staff sign in</a>}
 {message&&<p role="status" aria-live="polite" className="text-sm">{message}</p>}
 </div>;
}
