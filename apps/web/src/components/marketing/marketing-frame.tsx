import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

// The framed panel on the landing hero and the auth pages: a large rounded
// surface on the ember and sea-green washes. In dark the base is lifted a
// step toward white, a sea-green glow sits in one corner and an ember glow in
// the other, and the edge is drawn, so the frame reads against the page.
export function MarketingFrame({ className, ...rest }: ComponentProps<"div">) {
  return (
    <div
      className={cn(
        "relative isolate overflow-hidden rounded-[clamp(1.5rem,3vw,2.75rem)] bg-[radial-gradient(90%_80%_at_90%_10%,var(--t-hero-plan-end),transparent_70%),var(--t-hero-home-end)] ring-1 ring-line",
        "dark:bg-[radial-gradient(70%_60%_at_100%_0%,color-mix(in_oklch,var(--t-hero-plan-link)_42%,transparent),transparent_70%),radial-gradient(75%_65%_at_0%_100%,color-mix(in_oklch,var(--t-hero)_40%,transparent),transparent_70%),color-mix(in_oklch,var(--t-hero-home-end),white_10%)]",
        className,
      )}
      {...rest}
    />
  );
}
