import { useId } from "react";
import { brandGradient, fixed } from "@trace/ui-tokens";
import { cn } from "cn";

// The Trace mark: a brand-gradient squircle holding an open ring (a spending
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
  const id = useId().replace(/:/g, "");
  return (
    <svg viewBox={`0 0 ${S} ${S}`} className={cn("size-8 shrink-0", className)} aria-hidden="true">
      <defs>
        <linearGradient id={`${id}g`} x1="0" y1="0" x2="1" y2="1">
          {brandGradient.map((color, i) => (
            <stop key={color} offset={i / (brandGradient.length - 1)} stopColor={color} />
          ))}
        </linearGradient>
        <radialGradient id={`${id}w`} cx="0.95" cy="0" r="0.7">
          <stop offset="0" stopColor="#FFFFFF" stopOpacity="0.3" />
          <stop offset="1" stopColor="#FFFFFF" stopOpacity="0" />
        </radialGradient>
        <radialGradient id={`${id}v`} cx="0" cy="1" r="0.6">
          <stop offset="0" stopColor={fixed.glowViolet} stopOpacity="0.5" />
          <stop offset="1" stopColor={fixed.glowViolet} stopOpacity="0" />
        </radialGradient>
        <clipPath id={`${id}c`}>
          <rect width={S} height={S} rx={S * 0.225} />
        </clipPath>
      </defs>
      <g clipPath={`url(#${id}c)`}>
        <rect width={S} height={S} fill={`url(#${id}g)`} />
        <rect width={S} height={S} fill={`url(#${id}w)`} />
        <rect width={S} height={S} fill={`url(#${id}v)`} />
      </g>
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
      <span className="font-display text-[22px] font-bold tracking-[-0.03em] text-ink">Trace</span>
    </span>
  );
}
