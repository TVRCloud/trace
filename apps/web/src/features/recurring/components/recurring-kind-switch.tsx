import type { TransactionType } from "@trace/shared/transactions";
import { cn } from "@/lib/utils";

const KINDS: { value: TransactionType; label: string }[] = [
  { value: "expense", label: "Spent" },
  { value: "income", label: "Income" },
  { value: "transfer", label: "Moved" },
];

/** Spent / Income / Moved for a series. */
export function RecurringKindSwitch({ value, onChange }: { value: TransactionType; onChange: (type: TransactionType) => void }) {
  return (
    <div role="radiogroup" aria-label="Type" className="flex gap-1 rounded-full bg-card2 p-1">
      {KINDS.map((k) => (
        <button
          key={k.value}
          type="button"
          role="radio"
          aria-checked={value === k.value}
          onClick={() => onChange(k.value)}
          className={cn(
            "h-10 flex-1 rounded-full text-subhead font-semibold outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
            value === k.value ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink",
          )}
        >
          {k.label}
        </button>
      ))}
    </div>
  );
}
