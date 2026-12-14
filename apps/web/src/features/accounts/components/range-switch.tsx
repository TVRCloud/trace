import { NET_WORTH_RANGES, type NetWorthRange } from "@trace/shared/net-worth";
import { cn } from "@/lib/utils";

/** The net worth range as a compact pill of options (content width, 2.75rem tall to match the header buttons): 1M, 3M, 1Y, All. */
export function RangeSwitch({ value, onChange }: { value: NetWorthRange; onChange: (range: NetWorthRange) => void }) {
  return (
    <div role="radiogroup" aria-label="Range" className="flex shrink-0 gap-0.5 rounded-full bg-card2 p-1">
      {(Object.keys(NET_WORTH_RANGES) as NetWorthRange[]).map((r) => (
        <button
          key={r}
          type="button"
          role="radio"
          aria-checked={value === r}
          onClick={() => onChange(r)}
          className={cn(
            "h-9 min-w-10 rounded-full px-3 text-footnote font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
            value === r ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink",
          )}
        >
          {r}
        </button>
      ))}
    </div>
  );
}
