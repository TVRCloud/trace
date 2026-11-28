import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { BrandLockup } from "@/components/brand-mark";
import { ThemeToggle } from "@/components/theme-toggle";
import { HeroCard } from "@/features/landing/hero-card";

// Sign-in and sign-up layout: the form on the left, and on wide screens the
// graphite hero card on the right, so the product is visible while you sign in.
export function AuthShell({ children }: { children: ReactNode }) {
  return (
    <div className="grid min-h-dvh lg:grid-cols-[minmax(0,1fr)_minmax(0,1.05fr)]">
      <div className="flex flex-col px-[clamp(1rem,5vw,4rem)] pt-[max(env(safe-area-inset-top),1rem)] pb-8">
        <header className="flex h-14 items-center justify-between">
          <Link to="/" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <BrandLockup />
          </Link>
          <ThemeToggle />
        </header>
        <main className="mx-auto flex w-full max-w-md flex-1 flex-col justify-center py-10">{children}</main>
        <p className="text-center text-footnote text-ink3">Every rupee leaves a trace.</p>
      </div>
      <aside className="relative hidden overflow-hidden bg-[var(--t-hero-to)] lg:block" aria-hidden="true">
        <div className="absolute inset-0 bg-[radial-gradient(120%_80%_at_100%_100%,color-mix(in_srgb,var(--t-fixed-glow-ember)_38%,transparent),transparent_60%),radial-gradient(90%_70%_at_0%_0%,color-mix(in_srgb,var(--t-fixed-glow-slate)_30%,transparent),transparent_60%)]" />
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

export function AuthHeading({ title, subtitle }: { title: string; subtitle: ReactNode }) {
  return (
    <div className="mb-8">
      <h1 className="text-large-title">{title}</h1>
      <p className="mt-2 text-body text-ink2">{subtitle}</p>
    </div>
  );
}
