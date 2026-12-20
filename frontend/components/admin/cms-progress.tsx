import {Check} from "lucide-react";
import {editorialStage, type ReleaseRow} from "@/lib/cms-model";

export function Progress({status, release}: {status: string; release?: ReleaseRow}) {
  const {step, label} = editorialStage(status, release);
  const stages = ["Draft", "Content review", "Scheduling", "Release review"];
  return <div className="space-y-3">
    <div className="flex flex-wrap items-center justify-between gap-2 text-sm">
      <span className="font-medium text-muted-foreground">Publication progress</span>
      <strong className="font-semibold text-primary">{label}</strong>
    </div>
    <ol aria-label="Publication progress" className="grid grid-cols-2 gap-3 sm:grid-cols-4">
      {stages.map((name,index) => {
        const current = index === step;
        const done = index < step || (current && !!release?.reviewed && !release.withdrawn_at && !release.review_withdrawn_at);
        return <li key={name} aria-current={current ? "step" : undefined}
          className={"flex items-center gap-2 border-t-2 pt-2 text-sm " +
            (current ? "border-primary font-semibold text-primary" : done ? "border-primary/50" : "border-border text-muted-foreground")}>
          {done ? <><Check size={16} aria-hidden="true"/><span className="sr-only">Completed </span></> :
            <span aria-hidden="true" className="text-xs tabular-nums">0{index+1}</span>}
          {name}
        </li>;
      })}
    </ol>
  </div>;
}
