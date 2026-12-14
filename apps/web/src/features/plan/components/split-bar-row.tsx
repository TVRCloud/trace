import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { formatWhole } from "@trace/shared/money";

/**
 * One part of the split, drawn on the Plan hero's wash: its name, "₹38,900 of ₹44,000", and a bar in the bucket's colour.
 * The words carry the meaning; the bar is a picture of them, so it's a meter with the same words as its value. `pace`
 * (wants only) marks where an even month would be by today, with its own words for a screen reader.
 */
export function SplitBarRow({ label, value, target, color, pace }: { label: string; value: number; target: number; color: string; pace?: number }) {
  const { mask } = useHideBalance();
  const words = `${formatWhole(value)} of ${formatWhole(target)}`;
  return (
    <div className="flex flex-col gap-1.5">
      <span className="flex items-baseline justify-between gap-3">
        <span className="text-subhead">{label}</span>
        <span className="tabular text-footnote text-hero-ink2" aria-hidden="true">
          {mask(words)}
        </span>
      </span>
      <Meter
        label={label}
        value={value}
        max={target}
        color={color}
        marker={pace}
        onHero
        valueText={mask(`${words}${pace !== undefined ? `; by today an even month would be ${formatWhole(pace)}` : ""}`)}
      />
    </div>
  );
}
