import { cn } from "@/lib/utils";
import { type DayPoint, HEIGHT, SLOT, chartSummary, dayLabel, layoutDays } from "../utils/chart";

/**
 * Bars per day, stacked when there is more than one series. Hand-drawn SVG in a fluid viewBox, like the Trends chart:
 * no chart library, tokens only (`fills` are Tailwind fill classes). It has a one-sentence summary for screen readers
 * and a text table behind it, labels under the first and last day, and the top of the scale. The last day, usually
 * today and still filling, takes the ember in the first series.
 */
export function DayChart({
  points,
  seriesLabels,
  fills,
  noun,
  tall,
  className,
}: {
  points: readonly DayPoint[];
  seriesLabels: readonly string[];
  fills: readonly string[];
  /** What is counted, for the summary: "sign-ups". */
  noun: string;
  /** A taller plot. The overview row sets it on both charts so the pair reads as one band; leave it off for a small side chart. */
  tall?: boolean;
  className?: string;
}) {
  const { bars, ceiling } = layoutDays(points);
  const summary = chartSummary(points, noun);
  const width = Math.max(1, points.length) * SLOT;
  return (
    <figure className={cn("grid gap-2", className)}>
      <div className="relative">
        <svg viewBox={`0 0 ${width} ${HEIGHT}`} preserveAspectRatio="none" role="img" aria-label={summary} className={cn("block w-full overflow-visible", tall ? "h-[clamp(11rem,24vw,17rem)]" : "h-[clamp(8rem,18vw,11rem)]")}>
          <line x1={0} x2={width} y1={HEIGHT} y2={HEIGHT} className="stroke-line" strokeWidth={1} vectorEffect="non-scaling-stroke" />
          <line x1={0} x2={width} y1={0} y2={0} className="stroke-line2" strokeWidth={1} strokeDasharray="3 4" vectorEffect="non-scaling-stroke" />
          {bars.map((bar, i) =>
            bar.segments.map((s) =>
              s.height > 0 ? (
                <rect key={`${bar.date}-${s.series}`} x={bar.x} y={s.y} width={bar.width} height={s.height} className={i === bars.length - 1 && s.series === 0 ? "fill-hero" : fills[s.series]} />
              ) : null,
            ),
          )}
        </svg>
        <span className="tabular pointer-events-none absolute top-0 left-0 -translate-y-1/2 bg-card pr-1.5 text-caption text-ink2" aria-hidden="true">
          {ceiling.toLocaleString("en-IN")}
        </span>
      </div>
      <figcaption className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 text-caption text-ink2">
        <span>{points[0] ? dayLabel(points[0].date) : ""}</span>
        {seriesLabels.length > 1 ? (
          <ul className="flex flex-wrap items-center gap-x-4 gap-y-1">
            {seriesLabels.map((label, i) => (
              <li key={label} className="flex items-center gap-1.5">
                <svg viewBox="0 0 10 10" className="size-2.5" aria-hidden="true">
                  <rect width="10" height="10" rx="2" className={fills[i]} />
                </svg>
                {label}
              </li>
            ))}
          </ul>
        ) : null}
        <span>{points.at(-1) ? dayLabel(points.at(-1)!.date) : ""}</span>
      </figcaption>
      <table className="sr-only">
        <caption>{summary}</caption>
        <thead>
          <tr>
            <th scope="col">Day</th>
            {seriesLabels.map((l) => (
              <th key={l} scope="col">
                {l}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {points.map((p) => (
            <tr key={p.date}>
              <th scope="row">{dayLabel(p.date)}</th>
              {p.values.map((v, i) => (
                <td key={i}>{v}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  );
}
