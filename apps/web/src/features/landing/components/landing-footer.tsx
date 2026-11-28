import { BrandLockup } from "@/components/brand/brand-mark";

export function LandingFooter() {
  return (
    <footer className="border-t border-line2">
      <div className="page flex flex-col items-center justify-between gap-4 py-8 text-footnote text-ink3 sm:flex-row">
        <BrandLockup className="scale-90" />
        <p>© {new Date().getFullYear()} Trace. Every rupee leaves a trace.</p>
      </div>
    </footer>
  );
}
