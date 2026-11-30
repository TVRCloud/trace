import { cn } from "@/lib/utils";

// The Trace mark: a flat graphite squircle holding an open ring (a spending
// ring that's never quite full) and a centre dot. Same geometry as the mobile
// app's BrandMark (expense-tracker-mobile lib/shared/brand_mark.dart).

const S = 100;
const STROKE = S * 0.085;
const R = S * 0.27 - STROKE / 2;
const START = (-70 * Math.PI) / 180;
const SWEEP = (265 * Math.PI) / 180;
const C = S / 2;
const arcStart = [C + R * Math.cos(START), C + R * Math.sin(START)] as const;
const arcEnd = [C + R * Math.cos(START + SWEEP), C + R * Math.sin(START + SWEEP)] as const;
const ARC = `M ${arcStart[0].toFixed(2)} ${arcStart[1].toFixed(2)} A ${R} ${R} 0 1 1 ${arcEnd[0].toFixed(2)} ${arcEnd[1].toFixed(2)}`;

export function BrandMark({ className, spin = false }: { className?: string; spin?: boolean }) {
  return (
    <svg viewBox={`0 0 ${S} ${S}`} className={cn("size-8 shrink-0", className)} aria-hidden="true">
      <rect width={S} height={S} rx={S * 0.225} style={{ fill: "var(--t-hero-from)" }} />
      {/* A hairline keeps the tile visible on a dark page. */}
      <rect x="1" y="1" width={S - 2} height={S - 2} rx={S * 0.225 - 1} fill="none" stroke="rgb(255 255 255 / 0.14)" strokeWidth="2" />
      <path
        d={ARC}
        fill="none"
        stroke="#FFFFFF"
        strokeWidth={STROKE}
        strokeLinecap="round"
        className={spin ? "origin-center animate-[spin_1.4s_var(--ease-settle)_1]" : undefined}
      />
      <circle cx={C} cy={C} r={S * 0.05} fill="#FFFFFF" fillOpacity="0.92" />
    </svg>
  );
}

/** Mark plus the "Trace" wordmark. */
export function BrandLockup({ className }: { className?: string }) {
  return (
    <span className={cn("inline-flex items-center gap-2.5", className)}>
      <BrandMark className="size-8" />
      <span className="font-display text-title2 text-ink">Trace</span>
    </span>
  );
}
