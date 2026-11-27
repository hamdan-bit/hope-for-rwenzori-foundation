"use client";
import {useActionState} from "react";
import {login,loadFactors,verifyFactor,logout,type ActionState} from "@/app/staff/actions";
import {Button} from "@/components/ui/button";
const initial:ActionState={};
const inputClass="h-11 w-full rounded-lg border bg-background px-3 text-foreground";
function ErrorText({message}:{message?:string}){return message?<p role="alert" className="rounded-lg border border-gold/50 bg-muted p-3 text-sm">{message}</p>:null;}
export function LoginForm(){
 const [state,action,pending]=useActionState(login,initial);
 return <form action={action} className="space-y-4"><div><label htmlFor="email" className="mb-1 block text-sm font-semibold">Staff email</label><input id="email" name="email" type="email" required maxLength={254} autoComplete="username" className={inputClass}/></div><div><label htmlFor="password" className="mb-1 block text-sm font-semibold">Password</label><input id="password" name="password" type="password" required maxLength={1024} autoComplete="current-password" className={inputClass}/></div><ErrorText message={state.error}/><Button type="submit" className="w-full" disabled={pending}>{pending?"Signing in…":"Sign in"}</Button></form>
}
export function MfaForm(){
 const [setup,prepare,loading]=useActionState(loadFactors,initial);
 const [verified,verify,checking]=useActionState(verifyFactor,initial);
 const factors=setup.factors??[];
 return <div className="space-y-4">
 {!setup.factorId&&!factors.length&&<form action={prepare}><Button type="submit" className="w-full" disabled={loading}>{loading?"Checking…":"Continue with authenticator"}</Button></form>}
 <ErrorText message={setup.error}/>
 {setup.secret&&<div className="rounded-xl border bg-muted p-4"><p className="text-sm font-semibold">Add a new account in your authenticator app.</p><p className="mt-2 text-sm text-muted-foreground">Choose manual setup, time-based code, and enter this secret. Keep it private.</p><code className="mt-3 block select-all break-all rounded-md bg-card p-3 text-sm">{setup.secret}</code></div>}
 {(setup.factorId||factors.length>0)&&<form action={verify} className="space-y-4">
 {setup.factorId?<input type="hidden" name="factorId" value={setup.factorId}/>:<div><label htmlFor="factor" className="mb-1 block text-sm font-semibold">Authenticator</label><select id="factor" name="factorId" className={inputClass}>{factors.map(f=><option value={f.id} key={f.id}>{f.name}</option>)}</select></div>}
 <div><label htmlFor="code" className="mb-1 block text-sm font-semibold">Six-digit code</label><input id="code" name="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} required className={inputClass}/></div><ErrorText message={verified.error}/><Button type="submit" disabled={checking} className="w-full">{checking?"Verifying…":"Verify and continue"}</Button></form>}
 <form action={logout}><Button type="submit" variant="outline" className="w-full">Cancel and sign out</Button></form></div>
}
