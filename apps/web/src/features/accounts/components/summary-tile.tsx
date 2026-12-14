import { Card } from "@/components/layout/card";
import { cn } from "@/lib/utils";
import { SUMMARY_TILE_LAYOUT } from "../utils/summary-styles";

/** One figure with its label above and one line of what it is made of below, centred in the tile so it never reads as a figure over a blank block. */
export function SummaryTile({ label, value, note, tone = "text-ink" }: { label: string; value: string; note?: string; tone?: string }) {
  return (
    <Card as="div" padding="none" className={cn("flex flex-col", SUMMARY_TILE_LAYOUT)}>
      <p className="text-footnote text-ink2">{label}</p>
      <p className={cn("tabular font-display text-title3 sm:text-title1", tone)}>{value}</p>
      {note ? <p className="text-caption text-ink2 sm:text-footnote">{note}</p> : null}
    </Card>
  );
}
