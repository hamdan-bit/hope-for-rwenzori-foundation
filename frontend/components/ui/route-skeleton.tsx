export function RouteSkeleton({label="Loading page",kind="public"}:{label?:string;kind?:"public"|"donor"}){
 return <div className={kind==="public"?"container-shell py-12":"mx-auto w-full max-w-5xl p-6"} data-hfrf-loading={kind}>
 <p role="status" className="flex items-center gap-3 text-sm font-medium text-muted-foreground"><span className="hfrf-spinner" aria-hidden="true"/>{label}</p>
 <div aria-hidden="true" className="mt-5 space-y-5"><div className="hfrf-skeleton h-8 w-64 max-w-full rounded-lg bg-muted"/><div className="hfrf-skeleton h-4 w-96 max-w-full rounded bg-muted"/>
 <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">{[0,1,2].map(n=><div key={n} className="rounded-2xl border bg-card p-5"><div className="hfrf-skeleton h-24 rounded-xl bg-muted"/><div className="hfrf-skeleton mt-4 h-4 w-3/4 rounded bg-muted"/><div className="hfrf-skeleton mt-3 h-3 w-1/2 rounded bg-muted"/></div>)}</div></div></div>;
}
