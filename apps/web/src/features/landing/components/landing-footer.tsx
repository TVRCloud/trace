import { Link } from "@tanstack/react-router";
import { BrandLockup } from "@/components/brand/brand-mark";

const linkClass = "rounded-sm outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40";

export function LandingFooter() {
  return (
    <footer>
      <div className="page flex flex-col items-center justify-between gap-4 py-8 text-footnote text-ink2 sm:flex-row">
        <BrandLockup className="scale-90" />
        <nav aria-label="Footer" className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2">
          <span>© {new Date().getFullYear()} Trace</span>
          <Link to="/get-app" className={linkClass}>Get the Android app</Link>
          <Link to="/privacy" className={linkClass}>Privacy policy</Link>
          <Link to="/terms" className={linkClass}>Terms of use</Link>
        </nav>
      </div>
    </footer>
  );
}
