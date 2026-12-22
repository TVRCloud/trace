import { donutArcs, donutLabel, type DonutSlice } from "../utils/donut";

const R = 58;
const STROKE = 12;
const CIRCUMFERENCE = 2 * Math.PI * R;

/** The spending ring (hand-drawn SVG): one arc per slice with a small gap, the total in the middle. `centre` is what the ring holds (the total and its caption). */
export function DonutRing({ slices, centre }: { slices: DonutSlice[]; centre: React.ReactNode }) {
  const arcs = donutArcs(slices, CIRCUMFERENCE);
  return (
    <div className="relative size-36 shrink-0 sm:size-40">
      <svg role="img" aria-label={`Spending by category: ${donutLabel(slices)}`} viewBox="0 0 140 140" className="size-full -rotate-90">
        <circle cx="70" cy="70" r={R} fill="none" stroke="var(--t-card2)" strokeWidth={STROKE} />
        {arcs.map((arc, i) => (
          <circle key={arc.key} cx="70" cy="70" r={R} fill="none" stroke={slices[i]?.color} strokeWidth={STROKE} strokeDasharray={`${arc.dash} ${arc.gap}`} strokeDashoffset={arc.offset} />
        ))}
      </svg>
      <div className="absolute inset-0 grid place-items-center px-6 text-center">{centre}</div>
    </div>
  );
}
