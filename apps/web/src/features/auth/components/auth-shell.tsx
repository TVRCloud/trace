import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";
import { HeroCard } from "@/components/brand/hero-card";

// Sign-in and sign-up layout: the form on the left, and on wide screens the
// hero card on the right, so the product is visible while you sign in. The
// right panel is always dark (the `dark` class resolves every token there to
// the dark theme), so its hero card is the dark one in either theme.
export function AuthShell({ children }: { children: ReactNode }) {
  return (
    <div className="grid grid-cols-1 min-h-dvh lg:grid-cols-[minmax(0,1fr)_minmax(0,1.05fr)]">
      <div className="flex flex-col px-[clamp(1rem,5vw,4rem)] pt-[max(env(safe-area-inset-top),1rem)] pb-8">
        <header className="flex h-14 items-center justify-between">
          <Link to="/" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <BrandLockup />
          </Link>
          <ThemeToggle />
        </header>
        <main className="mx-auto flex w-full max-w-md flex-1 flex-col justify-center py-10">{children}</main>
        <p className="flex flex-wrap items-center justify-center gap-x-5 gap-y-1 text-center text-footnote text-ink3">
          <span>Every rupee leaves a trace.</span>
          <Link to="/get-app" className="hover:text-ink">Android app</Link>
          <Link to="/privacy" className="hover:text-ink">Privacy</Link>
          <Link to="/terms" className="hover:text-ink">Terms</Link>
        </p>
      </div>
      <aside className="dark relative hidden overflow-hidden bg-background lg:block" aria-hidden="true">
        <div className="relative flex h-full flex-col justify-center gap-10 px-[clamp(2rem,5vw,7rem)]">
          <p className="max-w-[18ch] font-display text-section text-hero-ink">
            Know where it went, without typing a thing.
          </p>
          <HeroCard className="w-full max-w-[clamp(20rem,32vw,36rem)]" />
        </div>
      </aside>
    </div>
  );
}
