import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";
import { AuthPanel } from "./auth-panel";

// Auth layout: the form on a calm surface on the left, and on wide screens a
// framed panel on the right that echoes the landing hero. On a phone: the form
// under a slim brand header.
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
      <AuthPanel />
    </div>
  );
}
