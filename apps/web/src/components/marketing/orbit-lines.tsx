import { cn } from "@/lib/utils";

/** Thin elliptical orbit lines drawn behind the floating cards. Decorative. */
export function OrbitLines({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 520 480" className={cn("pointer-events-none absolute inset-0 size-full", className)} fill="none" aria-hidden="true">
      <g className="stroke-ink/25" strokeWidth="1">
        <ellipse cx="260" cy="240" rx="250" ry="105" transform="rotate(-24 260 240)" />
        <ellipse cx="260" cy="240" rx="205" ry="225" transform="rotate(32 260 240)" />
        <ellipse cx="260" cy="240" rx="150" ry="62" transform="rotate(14 260 240)" />
      </g>
      <g className="fill-hero stroke-none">
        <circle cx="470" cy="150" r="5" />
        <circle cx="62" cy="392" r="4" />
      </g>
    </svg>
  );
}
