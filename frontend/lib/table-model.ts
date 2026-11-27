export function filterPage<T>(rows:T[],query:string,filter:string,page:number,size:number,searchText:(row:T)=>string,status:(row:T)=>string){
 const q=query.trim().toLocaleLowerCase();
 const matched=rows.filter(row=>(filter==="all"||status(row)===filter)&&(!q||searchText(row).toLocaleLowerCase().includes(q)));
 const safeSize=Math.max(1,Math.floor(size)||10);const pages=Math.max(1,Math.ceil(matched.length/safeSize));const current=Math.max(1,Math.min(pages,Math.floor(page)||1));
 return {rows:matched.slice((current-1)*safeSize,current*safeSize),total:matched.length,pages,current};
}
