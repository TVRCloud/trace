import { cn } from "@/lib/utils";
import { type DayPoint, chartSummary, dayLabel, layoutDays } from "../utils/chart";

/**
 * Bars per day, stacked when there is more than one series. Plain boxes in a fluid grid, no chart library, tokens only
 * (`fills` are Tailwind background classes). Each bar is thin and centred in its slot, so thirty bars read as a chart
 * even when few days have data. It has a one-sentence summary for screen readers and a text table behind it, labels
 * under the first and last day, and the top of the scale. With `accent`, the last day (usually today, still filling)
 * takes the ember in the first series; without it every bar stays neutral. A series with nothing in it is one plain
 * sentence, not an empty grid.
 */
export function DayChart({
  points,
  seriesLabels,
  fills,
  noun,
  accent = false,
  className,
}: {
  points: readonly DayPoint[];
  seriesLabels: readonly string[];
  fills: readonly string[];
  /** What is counted, for the summary: "sign-ups". */
  noun: string;
  accent?: boolean;
  className?: string;
}) {
  const { bars, ceiling } = layoutDays(points);
  const summary = chartSummary(points, noun);
  if (bars.every((b) => b.total === 0)) {
    return <p className={cn("grid h-[calc(clamp(9rem,16vw,11rem)+1.75rem)] place-items-center text-center text-body-sm text-ink2", className)}>{points.length > 0 ? `No ${noun} in the last ${points.length} days` : `No ${noun} in this period`}</p>;
  }
  return (
    <figure className={cn("grid gap-2", className)}>
      <div className="relative h-[clamp(9rem,16vw,11rem)] border-b border-line">
        <div aria-hidden="true" className="absolute inset-x-0 top-0 border-t border-dashed border-line2" />
        <div role="img" aria-label={summary} className="absolute inset-0 grid items-end" style={{ gridTemplateColumns: `repeat(${points.length}, minmax(0, 1fr))` }}>
          {bars.map((bar, i) => (
            <div key={bar.date} className="flex h-full flex-col-reverse items-center">
              {bar.segments.map((s) =>
                s.height > 0 ? <div key={s.series} className={cn("w-full max-w-2.5 last:rounded-t-xs", accent && i === bars.length - 1 && s.series === 0 ? "bg-hero" : fills[s.series])} style={{ height: `${s.height}%` }} /> : null,
              )}
            </div>
          ))}
        </div>
        <span className="tabular pointer-events-none absolute top-0 left-0 -translate-y-1/2 bg-card pr-1.5 text-footnote text-ink2" aria-hidden="true">
          {ceiling.toLocaleString("en-IN")}
        </span>
      </div>
      <figcaption className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 text-footnote text-ink2">
        <span>{points[0] ? dayLabel(points[0].date) : ""}</span>
        {seriesLabels.length > 1 ? (
          <ul className="flex flex-wrap items-center gap-x-4 gap-y-1">
            {seriesLabels.map((label, i) => (
              <li key={label} className="flex items-center gap-1.5">
                <span className={cn("size-2.5 rounded-xs", fills[i])} aria-hidden="true" />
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
