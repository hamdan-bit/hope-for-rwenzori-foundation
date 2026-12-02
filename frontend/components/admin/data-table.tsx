"use client";
import {useMemo,useState,useId,type ReactNode} from "react";
import {Search,ChevronLeft,ChevronRight,Inbox} from "lucide-react";
import {Button} from "@/components/ui/button";
import {Input,Select,Field} from "@/components/ui/form-fields";
import {filterPage} from "@/lib/table-model";
export type Column<T>={key:string;label:string;render:(row:T)=>ReactNode};
export function DataTable<T>({rows,columns,rowKey,searchText,status,label,totalVisible}:{rows:T[];columns:Column<T>[];rowKey:(row:T)=>string;searchText:(row:T)=>string;status:(row:T)=>string;label:string;totalVisible?:number}){
 const id=useId();const [query,setQuery]=useState("");const [filter,setFilter]=useState("all");const [page,setPage]=useState(1);const [size,setSize]=useState(10);
 const statuses=useMemo(()=>[...new Set(rows.map(status))].sort(),[rows,status]);
 const result=filterPage(rows,query,filter,page,size,searchText,status);
 return <div className="min-w-0 space-y-4">
 <div className="hfrf-table-toolbar grid gap-3 sm:grid-cols-[minmax(0,1fr)_minmax(120px,180px)_100px]">
 <Field id={id+"-search"} label="Search"><div className="relative"><Search size={16} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground"/><Input id={id+"-search"} className="pl-9" placeholder="Search records" value={query} onChange={e=>{setQuery(e.target.value);setPage(1);}} maxLength={120}/></div></Field>
 <Field id={id+"-filter"} label="Status"><Select id={id+"-filter"} value={filter} onChange={e=>{setFilter(e.target.value);setPage(1);}}><option value="all">All statuses</option>{statuses.map(s=><option key={s} value={s}>{s.replaceAll("_"," ")}</option>)}</Select></Field>
 <Field id={id+"-size"} label="Rows"><Select id={id+"-size"} value={size} onChange={e=>{setSize(Number(e.target.value));setPage(1);}}>{[10,20,50].map(n=><option key={n} value={n}>{n}</option>)}</Select></Field></div>
 {typeof totalVisible==="number"&&totalVisible>rows.length&&<p className="text-xs text-muted-foreground">Showing latest {rows.length} of {totalVisible} authorized records. Search and filters apply to this loaded window.</p>}
 {result.rows.length===0?<div role="status" className="rounded-xl border border-dashed p-8 text-center text-sm text-muted-foreground"><Inbox className="mx-auto mb-3" size={24}/>{rows.length?"No records match your filters.":"No records are available."}</div>:<div className="hfrf-table-region overflow-x-auto rounded-xl border" tabIndex={0} role="region" aria-label={label+" scrollable table"}><table className="hfrf-data-table w-full min-w-[580px] text-left text-sm"><caption className="sr-only">{label}</caption><thead className="bg-muted text-muted-foreground"><tr>{columns.map(c=><th key={c.key} scope="col" className="px-4 py-3 font-semibold">{c.label}</th>)}</tr></thead><tbody>{result.rows.map(row=><tr key={rowKey(row)} className="border-t hover:bg-accent/40">{columns.map(c=><td key={c.key} className="max-w-xs break-words px-4 py-3 align-top">{c.render(row)}</td>)}</tr>)}</tbody></table></div>}
 <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border bg-card p-3"><p aria-live="polite" className="text-xs text-muted-foreground">{result.total} matching records · Page {result.current} of {result.pages}</p><div className="flex gap-2"><Button type="button" variant="outline" size="sm" disabled={result.current<=1} onClick={()=>setPage(result.current-1)}><ChevronLeft size={15}/> Previous</Button><Button type="button" variant="outline" size="sm" disabled={result.current>=result.pages} onClick={()=>setPage(result.current+1)}>Next <ChevronRight size={15}/></Button></div></div>
 </div>;
}
