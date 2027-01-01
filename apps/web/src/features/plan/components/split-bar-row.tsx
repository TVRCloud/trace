import { formatWhole } from "@trace/shared/money";
import { Meter } from "@/components/ui/meter";
import { useHideBalance } from "@/hooks/use-hide-balance";

/**
 * One part of the split: its name and what belongs in it, a bar in the bucket's colour, and "₹38,900 of ₹44,000".
 * The words carry the meaning; the bar is a picture of them, so it's a meter with the same words as its value. `pace`
 * (wants only) marks where an even month would be by today, with its own words for a screen reader.
 */
export function SplitBarRow({ label, hint, value, target, color, pace }: { label: string; hint: string; value: number; target: number; color: string; pace?: number }) {
  const { mask } = useHideBalance();
  const words = `${formatWhole(value)} of ${formatWhole(target)}`;
  return (
    <div className="flex flex-col gap-1.5">
      <p className="text-footnote text-ink2">
        <span className="text-subhead text-ink">{label}</span> {hint}
      </p>
      <Meter label={label} value={value} max={target} color={color} marker={pace} valueText={mask(`${words}${pace !== undefined ? `; by today an even month would be ${formatWhole(pace)}` : ""}`)} />
      <span className="tabular text-footnote text-ink2" aria-hidden="true">
        {mask(words)}
      </span>
    </div>
  );
}
