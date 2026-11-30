import type { ComponentProps, ElementType } from "react";
import { cn } from "@/lib/utils";

// The one bold surface: graphite in both themes, fine grain, warm ember light
// low in one corner and cool slate light high in the other. The hero card, the
// Overview hero and the landing privacy band all draw it here, so the recipe
// lives in one place. Only this surface carries colour; the chrome stays quiet.

// Fine grain: specks of light so the graphite reads matte, not flat paint.
const grain =
  "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='120' height='120'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='2' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 .09 0'/%3E%3C/filter%3E%3Crect width='120' height='120' filter='url(%23n)'/%3E%3C/svg%3E\")";

const light = `radial-gradient(70% 60% at 100% 105%, color-mix(in srgb, var(--t-fixed-glow-ember) 42%, transparent), transparent 70%), radial-gradient(60% 50% at -5% -10%, color-mix(in srgb, var(--t-fixed-glow-slate) 40%, transparent), transparent 70%), ${grain}`;

type Props<T extends ElementType> = { as?: T } & Omit<ComponentProps<T>, "as">;

export function HeroSurface<T extends ElementType = "div">({ as, className, style, children, ...rest }: Props<T>) {
  const Tag: ElementType = as ?? "div";
  return (
    <Tag
      className={cn("relative isolate overflow-hidden rounded-xl text-hero-ink ring-1 ring-white/8", className)}
      style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))", ...style }}
      {...rest}
    >
      <div aria-hidden="true" className="pointer-events-none absolute inset-0 -z-10" style={{ backgroundImage: light }} />
      {children}
    </Tag>
  );
}
