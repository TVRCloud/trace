import { cn } from "@/lib/utils";

const TONE_FILL = {
  ok: "var(--t-row-green)",
  near: "var(--t-row-amber)",
  over: "var(--t-row-red)",
  hero: "var(--t-hero)",
} as const;

/**
 * A bar that pictures "value of max" (`role="meter"`). The words next to it carry the meaning, so pass them as
 * `valueText` when the numbers alone would not read well. `tone` picks the fill (never the accent link colour),
 * `color` overrides it with a token colour (a category or a bucket), `marker` draws a tick at that value (the pace,
 * the alert level) and `onHero` uses the hero card's track.
 */
export function Meter({
  label,
  value,
  max,
  tone = "ok",
  color,
  marker,
  size = "md",
  onHero = false,
  valueText,
  className,
}: {
  label: string;
  value: number;
  max: number;
  tone?: keyof typeof TONE_FILL;
  color?: string;
  marker?: number;
  size?: "sm" | "md";
  onHero?: boolean;
  valueText?: string;
  className?: string;
}) {
  const percent = (n: number) => (max > 0 ? Math.min(100, Math.max(0, (n / max) * 100)) : 0);
  const shown = Math.min(Math.max(value, 0), max);
  return (
    <span
      role="meter"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={max}
      aria-valuenow={shown}
      aria-valuetext={valueText}
      className={cn("relative block rounded-full", size === "sm" ? "h-1.5" : "h-2", onHero ? "bg-hero-line" : "bg-card2", className)}
    >
      <span
        className="block h-full rounded-full transition-[width] duration-700 ease-settle motion-reduce:transition-none"
        style={{ width: `${percent(value)}%`, backgroundColor: color ?? TONE_FILL[tone] }}
      />
      {marker !== undefined ? (
        <span className={cn("absolute top-1/2 h-[calc(100%+0.5rem)] w-0.5 -translate-x-1/2 -translate-y-1/2 rounded-full", onHero ? "bg-hero-ink" : "bg-ink3")} style={{ left: `${percent(marker)}%` }} aria-hidden="true" />
      ) : null}
    </span>
  );
}
