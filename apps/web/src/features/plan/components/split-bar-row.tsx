import { formatMoney } from "@trace/shared/money";
import { barPercent } from "@trace/shared/plan-split";

const money = (p: number) => formatMoney(p, { whole: true });

/**
 * One part of the split: its name, "₹38,900 of ₹44,000", and a bar in the bucket's colour. The words carry the
 * meaning; the bar is a picture of them, so it's a meter with the same words as its value. `pace` (wants only)
 * marks where an even month would be by today, with its own words for a screen reader.
 */
export function SplitBarRow({ label, value, target, color, pace }: { label: string; value: number; target: number; color: string; pace?: number }) {
  const fill = barPercent(value, target);
  const pacePercent = pace !== undefined ? barPercent(pace, target) : null;
  const words = `${money(value)} of ${money(target)}`;
  return (
    <div className="grid grid-cols-1 gap-1.5 sm:grid-cols-[6rem_minmax(0,1fr)] sm:items-center sm:gap-x-4">
      <span className="flex items-baseline justify-between gap-3 sm:contents">
        <span className="text-subhead">{label}</span>
        <span className="tabular text-footnote text-ink2 sm:hidden" aria-hidden="true">{words}</span>
      </span>
      <span className="flex flex-col gap-1">
        <span
          role="meter"
          aria-label={label}
          aria-valuemin={0}
          aria-valuemax={target}
          aria-valuenow={Math.min(value, target)}
          aria-valuetext={`${words}${pace !== undefined ? `; by today an even month would be ${money(pace)}` : ""}`}
          className="relative block h-2.5 rounded-full bg-card2"
        >
          <span className="block h-full rounded-full transition-[width] duration-700 ease-settle" style={{ width: `${fill}%`, backgroundColor: color }} />
          {pacePercent !== null ? <span className="absolute top-[-0.25rem] h-[1.125rem] w-0.5 -translate-x-1/2 rounded-full bg-ink" style={{ left: `${pacePercent}%` }} aria-hidden="true" /> : null}
        </span>
        <span className="tabular hidden text-footnote text-ink2 sm:block" aria-hidden="true">
          {words}
        </span>
      </span>
    </div>
  );
}
