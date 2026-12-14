import { Activity } from "lucide-react";
import { countByAction } from "../utils/activity-counts";
import { StatTile } from "@/components/layout/stat-tile";
import { StatStrip } from "@/components/layout/stat-strip";

/** Counts by kind of entry for the window loaded, so the log reads at a glance before the rows. */
export function ActivityStrip({ entries, more }: { entries: readonly { action: string }[]; more: boolean }) {
  const rows = countByAction(entries).slice(0, 4);
  if (rows.length === 0) return null;
  return (
    <StatStrip>
      {rows.map((r) => (
        <StatTile key={r.action} icon={Activity} label={r.label} value={r.count.toLocaleString("en-IN")} note={more ? "In the entries loaded" : "In the whole log"} />
      ))}
    </StatStrip>
  );
}
