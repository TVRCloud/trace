import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";
import { LEGAL_UPDATED } from "../utils/legal-info";

/** Shared frame for the privacy policy and the terms: a quiet header, a readable column, links between the two. */
export function LegalLayout({ title, intro, children }: { title: string; intro: string; children: ReactNode }) {
  return (
    <div className="min-h-dvh overflow-x-clip">
      <header className="border-b border-line2">
        <nav className="page flex h-16 items-center justify-between" aria-label="Main">
          <Link to="/" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <BrandLockup />
          </Link>
          <ThemeToggle />
        </nav>
      </header>
      <main className="page py-[clamp(2rem,6vw,5rem)]">
        <article className="mx-auto max-w-[44rem]">
          <h1 className="text-display text-ink">{title}</h1>
          <p className="mt-2 text-footnote text-ink3">Last updated {LEGAL_UPDATED}</p>
          <p className="mt-6 text-body text-ink2">{intro}</p>
          <div className="mt-10">{children}</div>
        </article>
      </main>
      <footer className="border-t border-line2">
        <div className="page flex flex-wrap items-center justify-between gap-4 py-8 text-footnote text-ink3">
          <p>© {new Date().getFullYear()} Trace</p>
          <p className="flex gap-5">
            <Link to="/privacy" className="hover:text-ink">Privacy policy</Link>
            <Link to="/terms" className="hover:text-ink">Terms of use</Link>
          </p>
        </div>
      </footer>
    </div>
  );
}
