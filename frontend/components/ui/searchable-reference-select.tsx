"use client";
import {useEffect,useId,useRef,useState} from "react";
import {Search,X} from "lucide-react";
import {Input,Select} from "@/components/ui/form-fields";
import type {SelectionOption} from "@/components/ui/searchable-select";

type Props={id?:string;name:string;label:string;options:readonly SelectionOption[];required?:boolean;disabled?:boolean;placeholder?:string};
/** Search narrows only supplied, authorized options. The actual select remains
 * visible, named, and required. No typed search text is a submitted value. */
export function SearchableReferenceSelect({id,name,label,options,required=true,disabled=false,placeholder}:Props){
 const uid=useId(),controlId=id??uid+"-reference";
 const select=useRef<HTMLSelectElement>(null),search=useRef<HTMLInputElement>(null);
 const [value,setValue]=useState(""),[query,setQuery]=useState("");
 const searchable=options.length>=6;
 const q=searchable?query.trim().toLocaleLowerCase():"";
 const selected=options.some(o=>o.value===value)?value:"";
 const matching=options.filter(o=>!q||o.label.toLocaleLowerCase().includes(q));
 const visible=options.filter(o=>!q||o.value===selected||o.label.toLocaleLowerCase().includes(q));
 useEffect(()=>{
  const form=select.current?.form;if(!form)return;
  function reset(){setValue("");setQuery("");}
  form.addEventListener("reset",reset);
  return ()=>form.removeEventListener("reset",reset);
 },[]);
 useEffect(()=>{if(value!==selected)setValue(selected);},[value,selected]);
 useEffect(()=>{if(!searchable)setQuery("");},[searchable]);
 return <div className="hfrf-reference-field min-w-0 space-y-1.5">
  <label htmlFor={controlId} className="block text-sm font-medium">{label}</label>
  <div className="hfrf-reference-control" data-searchable={searchable}>
   {searchable&&<div className="relative hfrf-reference-search">
    <Search size={16} aria-hidden="true" className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground"/>
    <Input ref={search} aria-label={"Search "+label+" options"} type="text" className="pl-9 pr-12" autoComplete="off" maxLength={120} placeholder="Search options…" value={query} disabled={disabled} onChange={e=>setQuery(e.target.value)}
     onKeyDown={e=>{if(e.nativeEvent.isComposing)return;if(e.key==="Enter"){e.preventDefault();select.current?.focus();}else if(e.key==="Escape"&&query){e.preventDefault();e.stopPropagation();setQuery("");}}}/>
    {query&&<button type="button" className="hfrf-search-clear" aria-label={"Clear "+label+" search"} disabled={disabled} onClick={()=>{setQuery("");search.current?.focus();}}><X size={16} aria-hidden="true"/></button>}
   </div>}
   <Select ref={select} id={controlId} name={name} required={required} disabled={disabled} value={selected}
    aria-describedby={q?controlId+"-matches":undefined} onChange={e=>{setValue(e.target.value);setQuery("");}}>
    <option value="">{placeholder??(required?"Choose record":"None")}</option>
    {visible.map(o=><option key={o.value} value={o.value}>{o.label}</option>)}
   </Select>
  </div>
  {q&&<p id={controlId+"-matches"} role="status" className="text-xs text-muted-foreground">{matching.length?matching.length+" matching options.":"No matching options."}{selected&&!matching.some(o=>o.value===selected)?" Current selection retained.":""}</p>}
 </div>;
}
