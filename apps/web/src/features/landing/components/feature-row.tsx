import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

const washes = {
  home: "bg-[linear-gradient(160deg,var(--t-hero-home-start)_30%,var(--t-hero-home-end))]",
  plan: "bg-[linear-gradient(160deg,var(--t-hero-plan-start)_30%,var(--t-hero-plan-end))]",
};

type Props = {
  title: string;
  body: string;
  /** What the screen shows, for people who can't see it. */
  alt: string;
  wash: keyof typeof washes;
  flip?: boolean;
  children: ReactNode;
};

/** Short copy beside one real screen drawn on a soft wash. `flip` puts the screen on the left. */
export function FeatureRow({ title, body, alt, wash, flip, children }: Props) {
  return (
    <article className="grid grid-cols-1 items-center gap-[clamp(1.5rem,4vw,4rem)] md:grid-cols-2">
      <div className={cn("max-w-[44ch]", flip && "md:order-2 md:justify-self-end")}>
        <h3 className="text-title1">{title}</h3>
        <p className="mt-3 text-body text-ink2">{body}</p>
      </div>
      <div className={cn("grid place-items-center rounded-xl p-[clamp(1.25rem,4vw,3.5rem)] ring-1 ring-line2", washes[wash], flip && "md:order-1")}>
        <div aria-hidden="true" className="w-full max-w-[24em] text-[clamp(0.8rem,0.55rem+1.2vw,1.05rem)]">
          {children}
        </div>
        <p className="sr-only">{alt}</p>
      </div>
    </article>
  );
}
