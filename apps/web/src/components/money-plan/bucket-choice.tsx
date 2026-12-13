import type { Bucket } from "@trace/shared/money-plan-schemas";
import { cn } from "@/lib/utils";
import { BUCKETS, BUCKET_COLORS, BUCKET_LABELS } from "@trace/shared/plan-buckets";

const OPTIONS: { value: Bucket | null; label: string; color: string }[] = [
  ...BUCKETS.map((b) => ({ value: b, label: BUCKET_LABELS[b], color: BUCKET_COLORS[b] })),
  { value: null, label: "Not sorted", color: BUCKET_COLORS.unsorted },
];

/**
 * Need, Want, Savings or Not sorted for one category: native radios (arrow keys move between them), drawn as pills
 * with the bucket's colour dot beside the word, never colour alone. `name` keeps each category's group separate.
 */
export function BucketChoice({ name, label, value, onChange, className }: { name: string; label: string; value: Bucket | null; onChange: (bucket: Bucket | null) => void; className?: string }) {
  return (
    <div role="radiogroup" aria-label={label} className={cn("flex flex-wrap gap-1.5", className)}>
      {OPTIONS.map((o) => {
        const on = value === o.value;
        return (
          <label
            key={o.label}
            className={cn(
              "flex min-h-9 cursor-pointer items-center gap-1.5 rounded-full px-3 text-caption font-semibold ring-1 transition-colors has-focus-visible:ring-3 has-focus-visible:ring-ring/40",
              on ? "bg-primary text-primary-foreground ring-primary" : "text-ink2 ring-line2 hover:bg-card2 hover:text-ink",
            )}
          >
            <input type="radio" name={name} className="sr-only" checked={on} onChange={() => onChange(o.value)} />
            <span className="size-2 rounded-full" style={{ backgroundColor: o.color }} aria-hidden="true" />
            {o.label}
          </label>
        );
      })}
    </div>
  );
}
