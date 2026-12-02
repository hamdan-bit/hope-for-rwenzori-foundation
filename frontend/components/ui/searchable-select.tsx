"use client";
import {useEffect,useId,useRef,useState,type KeyboardEvent} from "react";
import {Check} from "lucide-react";

export type SelectionOption={value:string;label:string};
type Props={id:string;value:string;options:readonly SelectionOption[];onChange:(value:string)=>void;placeholder?:string;disabled?:boolean};

/** Editable combobox for controlled, already-authorized client-side filter values.
 * Form-submission controls retain native select semantics separately. */
export function SearchableSelect({id,value,options,onChange,placeholder="Choose an option",disabled=false}:Props){
 const uid=useId(), listId=uid+"-options";
 const input=useRef<HTMLInputElement>(null),list=useRef<HTMLUListElement>(null);
 const [open,setOpen]=useState(false),[query,setQuery]=useState(""),[index,setIndex]=useState(0);
 const [up,setUp]=useState(false),[maxHeight,setMaxHeight]=useState(280);
 const shown=open&&!disabled;
 const selected=options.find(o=>o.value===value);
 const matches=options.filter(o=>o.label.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase()));
 const active=matches.length?Math.min(index,matches.length-1):-1;
 const optionId=(i:number)=>listId+"-"+i;
 function close(){setOpen(false);setQuery("");setIndex(0);}
 function openMenu(direction=1){
  if(disabled)return;
  setQuery("");setIndex(Math.max(0,options.findIndex(o=>o.value===value))+(direction===-1&& !selected?Math.max(0,options.length-1):0));setOpen(true);
 }
 function choose(o:SelectionOption){onChange(o.value);close();input.current?.focus();}
 useEffect(()=>{
  if(!shown)return;
  function place(){
   const r=input.current?.getBoundingClientRect();if(!r)return;
   const below=window.innerHeight-r.bottom-12,above=r.top-12;
   const upward=below<Math.min(200,above);
   setUp(upward);setMaxHeight(Math.max(88,Math.min(280,upward?above:below)));
  }
  place();window.addEventListener("resize",place);window.addEventListener("scroll",place,true);
  return ()=>{window.removeEventListener("resize",place);window.removeEventListener("scroll",place,true);};
 },[shown]);
 useEffect(()=>{
  if(!shown||active<0)return;
  const box=list.current,item=box?.children[active] as HTMLElement|undefined;
  if(!box||!item)return;
  const a=item.getBoundingClientRect(),b=box.getBoundingClientRect();
  if(a.bottom>b.bottom)box.scrollTop+=a.bottom-b.bottom;
  else if(a.top<b.top)box.scrollTop-=b.top-a.top;
 },[shown,active,query]);
 function key(e:KeyboardEvent<HTMLInputElement>){
  if(e.nativeEvent.isComposing)return;
  if(e.key==="ArrowDown"||e.key==="ArrowUp"){
   e.preventDefault();const direction=e.key==="ArrowDown"?1:-1;
   if(!shown)openMenu(direction);
   else if(matches.length)setIndex(Math.max(0,Math.min(matches.length-1,active+direction)));
  }else if(e.key==="Enter"){
   e.preventDefault();if(!shown)openMenu();else if(active>=0)choose(matches[active]);
  }else if(e.key==="Escape"&&shown){e.preventDefault();e.stopPropagation();close();}
  else if(e.key==="Tab"&&shown)close();
 }
 return <div className="hfrf-picker" data-open={shown} data-up={up}>
  <input ref={input} id={id} className="hfrf-picker-input" role="combobox" aria-autocomplete="list" aria-expanded={shown}
   aria-controls={listId} aria-activedescendant={shown&&active>=0?optionId(active):undefined}
   autoComplete="off" spellCheck={false} disabled={disabled} placeholder={placeholder}
   value={shown?query:selected?.label??""} onFocus={e=>{if(!shown)e.currentTarget.select();}}
   onClick={()=>{if(!shown)openMenu();}} onBlur={close}
   onChange={e=>{setOpen(true);setQuery(e.target.value);setIndex(0);}} onKeyDown={key}/>
  <span className="hfrf-picker-arrow" aria-hidden="true"/>
  <div className="hfrf-picker-menu" hidden={!shown} aria-hidden={!shown}>
   <ul ref={list} id={listId} role="listbox" aria-label="Available options" style={{maxHeight}}>
    {matches.map((o,i)=><li key={o.value} id={optionId(i)} role="option" aria-selected={o.value===value}
      data-active={i===active} onPointerDown={e=>e.preventDefault()} onClick={()=>choose(o)}>
      <span>{o.label}</span>{o.value===value&&<Check size={15} aria-hidden="true"/>}
    </li>)}
   </ul>
   {!matches.length&&<p role="status" className="hfrf-picker-empty">No matching options.</p>}
  </div>
 </div>;
}
