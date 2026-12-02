"use client";
import {useActionState,useEffect,useRef,useState} from "react";
import Script from "next/script";
import {publicIntake} from "@/app/(public)/intake-actions";
import {Button} from "@/components/ui/button";
import {Input,Textarea,Select} from "@/components/ui/form-fields";
export function IntakeForm({kind,enabled=false,siteKey=""}:{kind:"contact"|"volunteer"|"subscribe";enabled?:boolean;siteKey?:string}){
 const [s,a,p]=useActionState(publicIntake,{}),[key,setKey]=useState("");const host=useRef<HTMLDivElement>(null);
 useEffect(()=>{setKey(crypto.randomUUID());},[]);
 useEffect(()=>{if(!enabled||kind==="subscribe")return;const api=()=> (window as unknown as {turnstile?:{render:(el:HTMLElement,o:Record<string,unknown>)=>string;remove:(id:string)=>void}}).turnstile;let widget:string|undefined;const init=()=>{if(!widget&&host.current&&api())widget=api()!.render(host.current,{sitekey:siteKey,action:kind});};const timer=window.setInterval(init,250);init();return()=>{clearInterval(timer);if(widget)api()?.remove(widget);};},[enabled,kind,siteKey,s]);
 const disabled=!enabled||kind==="subscribe"||!!s.message;
 return <section className="hfrf-public-intake rounded-2xl border bg-card p-5 sm:p-7"><h2 className="display mb-3 break-words text-3xl">{kind==="contact"?"Send an enquiry":kind==="volunteer"?"Apply to volunteer":"Newsletter sign-up"}</h2>{disabled&&<p role="status" className="hfrf-intake-notice mb-4 text-sm text-muted-foreground">{s.message??(kind==="subscribe"?"Newsletter sign-up is not open until secure confirmation and unsubscribe delivery are configured.":"Submissions are disabled in this development environment. Do not enter real personal information.")}</p>}
 <form action={a} className="space-y-4"><input type="hidden" name="kind" value={kind}/><input type="hidden" name="request_key" value={key}/><fieldset disabled={disabled||p} className="space-y-4 disabled:opacity-60">
 {kind!=="subscribe"&&<label className="block text-sm font-medium">Name<Input name="name" autoComplete="name" required maxLength={250}/></label>}
 <label className="block text-sm font-medium">Email<Input name="email" type="email" autoComplete="email" required maxLength={320}/></label>
 {kind==="contact"&&<><label className="block text-sm font-medium">Subject<Input name="subject" required maxLength={250}/></label><label className="block text-sm font-medium">Message<Textarea name="message" required maxLength={5000}/></label></>}
 {kind==="volunteer"&&<><label className="block text-sm font-medium">Phone (optional)<Input name="phone" type="tel" autoComplete="tel" maxLength={80}/></label><label className="block text-sm font-medium">Why would you like to volunteer?<Textarea name="motivation" required maxLength={5000}/></label></>}
 {kind==="subscribe"&&<label className="block text-sm font-medium">Topic<Select name="topic"><option value="newsletter">Newsletter</option><option value="campaign_updates">Campaign updates</option><option value="impact_reports">Impact reports</option></Select></label>}
 <label className="flex items-start gap-2 text-sm"><input type="checkbox" name="consent" value="yes" required/>I agree that the foundation may use these details only to process this request. Do not include sensitive personal information.</label><div aria-hidden="true" className="hidden"><input name="website" tabIndex={-1} autoComplete="off"/></div>
 {enabled&&kind!=="subscribe"&&<><Script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" strategy="afterInteractive"/><div ref={host}/></>}
 <Button type="submit" disabled={disabled||p||!key}>{p?"Submitting…":kind==="contact"?"Submit enquiry":kind==="volunteer"?"Submit application":"Request subscription"}</Button></fieldset>{s.error&&<p role="alert" className="text-sm text-red-700 dark:text-red-300">{s.error}</p>}</form></section>;
}
