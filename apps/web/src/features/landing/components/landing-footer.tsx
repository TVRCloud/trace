import { Link } from "@tanstack/react-router";
import { BrandLockup } from "@/components/brand/brand-mark";

export function LandingFooter() {
  return (
    <footer className="border-t border-line2">
      <div className="page flex flex-col items-center justify-between gap-4 py-8 text-footnote text-ink3 sm:flex-row">
        <BrandLockup className="scale-90" />
        <p className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2">
          <span>© {new Date().getFullYear()} Trace. Every rupee leaves a trace.</span>
          <Link to="/get-app" className="hover:text-ink">Get the Android app</Link>
          <Link to="/privacy" className="hover:text-ink">Privacy policy</Link>
          <Link to="/terms" className="hover:text-ink">Terms of use</Link>
        </p>
      </div>
    </footer>
  );
}
