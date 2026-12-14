import { Clock, Moon, RotateCw, Send } from "lucide-react";
import type { AdminQueue } from "@trace/shared/admin-dashboard";
import { StatTile } from "@/components/layout/stat-tile";
import { StatStrip } from "@/components/layout/stat-strip";

const n = (v: number) => v.toLocaleString("en-IN");

/** The four reasons something waits, each with its count and a line on why. */
export function QueueStrip({ counts, loading, failed, onRetry }: { counts: AdminQueue["counts"] | undefined; loading: boolean; failed: boolean; onRetry: () => void }) {
  const common = { state: loading ? ("loading" as const) : failed ? ("error" as const) : ("ready" as const), onRetry };
  return (
    <StatStrip>
      <StatTile icon={Moon} label="Waiting for quiet hours" value={counts ? n(counts.quietHours) : ""} note="Held until the person's quiet hours end" {...common} />
      <StatTile icon={Clock} label="Over today's limit" value={counts ? n(counts.dailyCap) : ""} note="Already had their pushes for today; sent tomorrow" {...common} />
      <StatTile icon={Send} label="Due now" value={counts ? n(counts.dueNow) : ""} note="Goes out on the next run" {...common} />
      <StatTile icon={RotateCw} label="Retrying" value={counts ? n(counts.retrying) : ""} note="Google or the network said try again" {...common} />
    </StatStrip>
  );
}
