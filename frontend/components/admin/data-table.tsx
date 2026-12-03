"use client";
import {useMemo,useState,useId,type ReactNode} from "react";
import {Search,ChevronLeft,ChevronRight,Inbox,X,Filter} from "lucide-react";
import {Button} from "@/components/ui/button";
import {Input,Field} from "@/components/ui/form-fields";
import {SearchableSelect} from "@/components/ui/searchable-select";
import {filterPage} from "@/lib/table-model";
export type Column<T>={key:string;label:string;render:(row:T)=>ReactNode};
export function DataTable<T>({rows,columns,rowKey,searchText,status,label,totalVisible}:{rows:T[];columns:Column<T>[];rowKey:(row:T)=>string;searchText:(row:T)=>string;status:(row:T)=>string;label:string;totalVisible?:number}){
 const id=useId();const [query,setQuery]=useState("");const [filter,setFilter]=useState("all");const [page,setPage]=useState(1);const [size,setSize]=useState(10);
 const statuses=useMemo(()=>[...new Set(rows.map(status))].sort(),[rows,status]);
 const statusOptions=[{value:"all",label:"All statuses"},...statuses.map(s=>({value:s,label:s.replaceAll("_"," ")}))];
 const rowOptions=[10,20,50].map(n=>({value:String(n),label:String(n)}));
 const reset=()=>{setQuery("");setFilter("all");setPage(1);};
 const result=filterPage(rows,query,filter,page,size,searchText,status);
 return <div className="min-w-0 space-y-4">
 <div className="hfrf-table-toolbar grid gap-3 sm:grid-cols-[minmax(0,1fr)_minmax(120px,180px)_100px]">
 <Field id={id+"-search"} label="Search"><div className="relative"><Search aria-hidden="true" size={16} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground"/><Input id={id+"-search"} className="pl-9 pr-12" placeholder="Search records" value={query} onChange={e=>{setQuery(e.target.value);setPage(1);}} maxLength={120}/>{query&&<button type="button" className="hfrf-search-clear" aria-label="Clear search" onClick={()=>{setQuery("");setPage(1);document.getElementById(id+"-search")?.focus();}}><X size={16} aria-hidden="true"/></button>}</div></Field>
 <Field id={id+"-filter"} label="Status"><SearchableSelect id={id+"-filter"} value={filter} onChange={v=>{setFilter(v);setPage(1);}} options={statusOptions} placeholder="Search statuses"/></Field>
 <Field id={id+"-size"} label="Rows"><SearchableSelect id={id+"-size"} value={String(size)} onChange={v=>{setSize(Number(v));setPage(1);}} options={rowOptions} placeholder="Rows"/></Field>
 {(query||filter!=="all")&&<div className="hfrf-filter-summary sm:col-span-3"><Filter size={15} aria-hidden="true"/><span>Active filters</span>{query&&<button type="button" className="hfrf-filter-chip" aria-label="Remove search filter" onClick={()=>{setQuery("");setPage(1);document.getElementById(id+"-search")?.focus();}}>Search <X size={14} aria-hidden="true"/></button>}{filter!=="all"&&<button type="button" className="hfrf-filter-chip" aria-label="Remove status filter" onClick={()=>{setFilter("all");setPage(1);document.getElementById(id+"-filter")?.focus();}}>{filter.replaceAll("_"," ")} <X size={14} aria-hidden="true"/></button>}<Button type="button" variant="outline" size="sm" onClick={()=>{reset();document.getElementById(id+"-search")?.focus();}}>Reset filters</Button></div>}</div>
 {typeof totalVisible==="number"&&totalVisible>rows.length&&<p className="text-xs text-muted-foreground">Showing latest {rows.length} of {totalVisible} authorized records. Search and filters apply to this loaded window.</p>}
 {result.rows.length===0?<div role="status" className="rounded-xl border border-dashed p-8 text-center text-sm text-muted-foreground"><Inbox className="mx-auto mb-3" size={24}/>{rows.length?"No records match your filters.":"No records are available."}</div>:<div className="hfrf-table-region overflow-x-auto rounded-xl border" tabIndex={0} role="region" aria-label={label+" scrollable table"}><table className="hfrf-data-table w-full min-w-[580px] text-left text-sm"><caption className="sr-only">{label}</caption><thead className="bg-muted text-muted-foreground"><tr>{columns.map(c=><th key={c.key} scope="col" className="px-4 py-3 font-semibold">{c.label}</th>)}</tr></thead><tbody>{result.rows.map(row=><tr key={rowKey(row)} className="border-t hover:bg-accent/40">{columns.map(c=><td key={c.key} className="max-w-xs break-words px-4 py-3 align-top">{c.render(row)}</td>)}</tr>)}</tbody></table></div>}
 <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border bg-card p-3"><p aria-live="polite" className="text-xs text-muted-foreground">{result.total} matching records · Page {result.current} of {result.pages}</p><div className="flex gap-2"><Button type="button" variant="outline" size="sm" disabled={result.current<=1} onClick={()=>setPage(result.current-1)}><ChevronLeft size={15}/> Previous</Button><Button type="button" variant="outline" size="sm" disabled={result.current>=result.pages} onClick={()=>setPage(result.current+1)}>Next <ChevronRight size={15}/></Button></div></div>
 </div>;
}
