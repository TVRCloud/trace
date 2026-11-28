import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";

/** Sticky top bar for signed-in pages. Routes pass feature actions (e.g. sign out) in `actions`. */
export function AppHeader({ actions }: { actions?: ReactNode }) {
  return (
    <header className="sticky top-0 z-10 border-b border-line2 bg-background/80 backdrop-blur-xl">
      <div className="page flex h-16 items-center justify-between">
        <Link to="/app" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <BrandLockup />
        </Link>
        <div className="flex items-center gap-1">
          <ThemeToggle />
          {actions}
        </div>
      </div>
    </header>
  );
}
