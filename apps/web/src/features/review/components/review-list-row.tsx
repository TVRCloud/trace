import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/** One line of the Review list on a wide window: what it is and how much. Opening it shows the full card in the side panel. */
export function ReviewListRow({ lead, title, detail, amount, selected, onSelect }: { lead?: ReactNode; title: string; detail: string; amount: ReactNode; selected: boolean; onSelect: () => void }) {
  return (
    <li>
      <button
        type="button"
        onClick={onSelect}
        aria-pressed={selected}
        className={cn(
          "flex w-full items-center gap-3 rounded-xl bg-card p-3.5 text-left ring-1 outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
          selected ? "ring-link/60 bg-card2" : "ring-line2 hover:bg-card2",
        )}
      >
        {lead}
        <span className="min-w-0 flex-1">
          <span className="block truncate text-headline">{title}</span>
          <span className="block truncate text-footnote text-ink2">{detail}</span>
        </span>
        <span className="tabular text-headline">{amount}</span>
      </button>
    </li>
  );
}
