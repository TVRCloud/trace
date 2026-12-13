import type { ComponentProps, ElementType } from "react";
import { cn } from "@/lib/utils";

// The hero card's surface. It follows the theme: in light, a raised white card
// with a tiny tonal step toward the page, a hairline at ink 9% and a small
// neutral shadow; in dark, one lifted step above `card` with a 1px top
// highlight and no shadow (dark separates by tone). No glow or grain:
// the figure and the day bars carry the card. The Overview hero, the Accounts
// net worth hero, the Plan month hero, the landing HeroCard and the privacy
// band all draw it here, so the recipe lives in one place.

// `tone` tints the wash: "home" is a warm ember wash, "plan" a sea-green one
// (160deg, tokens `hero-home-*` / `hero-plan-*`). The default stays the neutral card.
const tones = {
  neutral: "bg-linear-to-b from-hero-surface to-hero-surface2",
  home: "bg-[linear-gradient(160deg,var(--t-hero-home-start)_40%,var(--t-hero-home-end))] dark:bg-[linear-gradient(160deg,var(--t-hero-home-start)_35%,var(--t-hero-home-end))]",
  plan: "bg-[linear-gradient(160deg,var(--t-hero-plan-start)_40%,var(--t-hero-plan-end))] dark:bg-[linear-gradient(160deg,var(--t-hero-plan-start)_35%,var(--t-hero-plan-end))]",
};

type Props<T extends ElementType> = { as?: T; tone?: keyof typeof tones } & Omit<ComponentProps<T>, "as" | "tone">;

export function HeroSurface<T extends ElementType = "div">({ as, tone = "neutral", className, children, ...rest }: Props<T>) {
  const Tag: ElementType = as ?? "div";
  return (
    <Tag
      className={cn(
        "relative isolate overflow-hidden rounded-xl text-hero-ink",
        tones[tone],
        "shadow-[0_1px_2px_rgb(17_17_19/0.04),0_8px_24px_-12px_rgb(17_17_19/0.12)] ring-1 ring-hero-line",
        "dark:shadow-[inset_0_1px_0_var(--t-hero-line)] dark:ring-0",
        className,
      )}
      {...rest}
    >
      {children}
    </Tag>
  );
}
