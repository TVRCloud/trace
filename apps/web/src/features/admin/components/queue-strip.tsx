import { Clock, Moon, RotateCw, Send } from "lucide-react";
import type { AdminQueue } from "@trace/shared/admin-dashboard";
import { AdminStatTile } from "./admin-stat-tile";
import { StatStrip } from "./stat-strip";

const n = (v: number) => v.toLocaleString("en-IN");

/** The four reasons something waits, each with its count and a line on why. */
export function QueueStrip({ counts, loading, failed, onRetry }: { counts: AdminQueue["counts"] | undefined; loading: boolean; failed: boolean; onRetry: () => void }) {
  const common = { loading, failed, onRetry };
  return (
    <StatStrip>
      <AdminStatTile icon={Moon} label="Waiting for quiet hours" value={counts ? n(counts.quietHours) : ""} note="Held until the person's quiet hours end" {...common} />
      <AdminStatTile icon={Clock} label="Over today's limit" value={counts ? n(counts.dailyCap) : ""} note="Already had their pushes for today; sent tomorrow" {...common} />
      <AdminStatTile icon={Send} label="Due now" value={counts ? n(counts.dueNow) : ""} note="Goes out on the next run" {...common} />
      <AdminStatTile icon={RotateCw} label="Retrying" value={counts ? n(counts.retrying) : ""} note="Google or the network said try again" {...common} />
    </StatStrip>
  );
}
