import { useId } from "react";
import { sparkline } from "../utils/sparkline";

const W = 150;
const H = 56;

/** The net worth trend: a smooth line fading in from the left, ending in a glowing ember dot. Decoration with a label; nothing when there are fewer than two days of history. */
export function NetWorthSparkline({ values, label }: { values: readonly number[]; label: string }) {
  const id = useId();
  const spark = sparkline(values, W, H);
  if (!spark) return <span aria-hidden="true" className="h-14 w-[9.5rem] shrink-0" />;
  return (
    <svg role="img" aria-label={label} viewBox={`0 0 ${W} ${H}`} className="h-14 w-[9.5rem] shrink-0 overflow-visible">
      <defs>
        <linearGradient id={id} x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="var(--t-hero)" stopOpacity="0.2" />
          <stop offset="1" stopColor="var(--t-ember-start)" />
        </linearGradient>
      </defs>
      <path d={spark.line} fill="none" stroke={`url(#${id})`} strokeWidth="2.5" strokeLinecap="round" />
      <circle cx={spark.last.x} cy={spark.last.y} r="8" fill="var(--t-hero)" opacity="0.28" />
      <circle cx={spark.last.x} cy={spark.last.y} r="4" fill="var(--t-ember-start)" />
    </svg>
  );
}
