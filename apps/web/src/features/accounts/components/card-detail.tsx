import { cn } from "@/lib/utils";

/** One label and its value on a card: "Bill date", "The 5th". */
export function CardDetail({ label, value, tone }: { label: string; value: string; tone?: string }) {
  return (
    <div className="flex items-baseline justify-between gap-3">
      <dt className="text-footnote text-ink2">{label}</dt>
      <dd className={cn("tabular min-w-0 text-right text-subhead", tone)}>{value}</dd>
    </div>
  );
}
