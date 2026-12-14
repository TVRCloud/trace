import { cn } from "@/lib/utils";
import { SUMMARY_TILE } from "../utils/summary-styles";

/** One figure with its label above and one line of what it is made of below, centred in the tile so it never reads as a figure over a blank block. */
export function SummaryTile({ label, value, note, tone = "text-ink" }: { label: string; value: string; note?: string; tone?: string }) {
  return (
    <div className={SUMMARY_TILE}>
      <p className="text-footnote text-ink2">{label}</p>
      <p className={cn("tabular font-display text-title3 sm:text-title1", tone)}>{value}</p>
      {note ? <p className="text-caption text-ink2 sm:text-footnote">{note}</p> : null}
    </div>
  );
}
