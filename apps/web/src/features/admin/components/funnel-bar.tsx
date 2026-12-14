import { cn } from "@/lib/utils";
import { type Funnel, funnelSegments } from "../utils/delivery";

const FILL = { sentToPhone: "bg-ink", waiting: "bg-ink2", inboxOnly: "bg-ink3" } as const;

/** Where everyone who got the message stands, as one bar split into sent to a phone, waiting and inbox only, with a legend that gives the counts. */
export function FunnelBar({ funnel }: { funnel: Funnel }) {
  const parts = funnelSegments(funnel);
  return (
    <div className="grid gap-2">
      <div className="flex h-2.5 gap-0.5 overflow-hidden rounded-full bg-card2" role="img" aria-label={parts.map((p) => `${p.label}: ${p.count}`).join(", ")}>
        {parts.map((p) => (p.share > 0 ? <div key={p.key} className={cn("h-full min-w-1", FILL[p.key])} style={{ width: `${p.share * 100}%` }} /> : null))}
      </div>
      <ul className="flex flex-wrap gap-x-5 gap-y-1 text-footnote text-ink2">
        {parts.map((p) => (
          <li key={p.key} className="flex items-center gap-1.5">
            <span className={cn("size-2.5 rounded-full", FILL[p.key])} aria-hidden="true" />
            {p.label} <span className="tabular text-ink">{p.count.toLocaleString("en-IN")}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}
