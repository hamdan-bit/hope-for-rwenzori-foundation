"use server";
import {headers} from "next/headers";
import {createHmac,randomUUID} from "node:crypto";
import {intakeConfig} from "@/lib/public-intake";
export type State={message?:string;error?:string};
const val=(f:FormData,k:string)=>typeof f.get(k)==="string"?String(f.get(k)).trim():"";
const unavailable={error:"This form is currently unavailable. No submission was recorded by this page."};
export async function publicIntake(_:State,f:FormData):Promise<State>{
 const kind=val(f,"kind");if(kind!=="contact"&&kind!=="volunteer")return unavailable;
 const conf=await intakeConfig();if(!conf[kind])return unavailable;
 const name=val(f,"name"),email=val(f,"email"),token=val(f,"cf-turnstile-response"),request_key=val(f,"request_key");
 if(!name||name.length>250||email.length>320||!/^\S+@[^\s@]+\.[^\s@]+$/.test(email)||val(f,"consent")!=="yes"||val(f,"website")||!token||token.length>2048||!/^[0-9a-f-]{36}$/i.test(request_key))return {error:"Check the required fields, consent and verification challenge."};
 const secret=process.env.HFRF_INTAKE_PROXY_SECRET!,h=await headers(),ip=h.get("x-vercel-forwarded-for")?.split(",")[0]?.trim()||"unknown";
 const args:Record<string,unknown>={name,email,request_key,consent:true};
 if(kind==="contact"){const subject=val(f,"subject"),message=val(f,"message");if(!subject||subject.length>250||!message||message.length>5000)return {error:"Enter a valid subject and message."};Object.assign(args,{subject,message,client_hash:createHmac("sha256",secret).update(ip).digest("hex")});}
 else{const motivation=val(f,"motivation"),phone=val(f,"phone");if(!motivation||motivation.length>5000||phone.length>80)return {error:"Enter your motivation and a valid optional phone number."};Object.assign(args,{motivation,phone});}
 try{const challenge=await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify",{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:new URLSearchParams({secret:process.env.HFRF_TURNSTILE_SECRET!,response:token,idempotency_key:randomUUID()}),cache:"no-store",redirect:"error",signal:AbortSignal.timeout(6000)});const v=await challenge.json();if(!challenge.ok||v.success!==true||v.hostname!==process.env.HFRF_INTAKE_HOSTNAME||v.action!==kind)return {error:"Verification failed. Refresh the page and retry."};
 const res=await fetch("https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service/"+kind,{method:"POST",headers:{"Content-Type":"application/json","X-HFRF-Intake-Secret":secret},body:JSON.stringify(args),cache:"no-store",redirect:"error",signal:AbortSignal.timeout(12000)});const data=await res.json();if(!res.ok||data.version!==1||data.data?.accepted!==true)return {error:"Submission not confirmed. Please do not repeatedly submit; try again later."};return {message:"Your submission was received. This does not confirm an email reply or volunteer approval."};
 }catch{return {error:"Submission not confirmed. Please try again later."};}
}
