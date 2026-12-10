import type { BudgetLevel } from "@trace/shared/budgets";

const LEVEL_COLOR: Record<BudgetLevel, string> = {
  ok: "var(--t-row-green)",
  near: "var(--t-row-amber)",
  over: "var(--t-row-red)",
  paused: "var(--t-row-graphite)",
};

/** A ring of spent ÷ limit (old budgets hero), coloured by level; the centre holds the words. */
export function BudgetRing({ share, level, children }: { share: number; level: BudgetLevel; children: React.ReactNode }) {
  const r = 42;
  const length = 2 * Math.PI * r;
  const shown = Math.min(1, Math.max(0, share));
  return (
    <div className="relative mx-auto aspect-square w-[min(100%,12rem)]">
      <svg viewBox="0 0 100 100" className="size-full -rotate-90" aria-hidden="true">
        <circle cx="50" cy="50" r={r} fill="none" style={{ stroke: "var(--t-card2)" }} strokeWidth="8" />
        <circle
          cx="50"
          cy="50"
          r={r}
          fill="none"
          // A CSS variable only works in style, not in an SVG attribute (the arc was not drawn).
          style={{ stroke: LEVEL_COLOR[level] }}
          strokeWidth="8"
          strokeLinecap="round"
          strokeDasharray={length}
          strokeDashoffset={length * (1 - shown)}
          className="transition-[stroke-dashoffset] duration-700 ease-settle"
        />
      </svg>
      <div className="absolute inset-0 grid place-items-center text-center">{children}</div>
    </div>
  );
}

export { LEVEL_COLOR };
