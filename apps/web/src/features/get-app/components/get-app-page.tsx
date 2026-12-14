import { Link } from "@tanstack/react-router";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";
import { DownloadCard } from "./download-card";
import { GetAppFaq } from "./get-app-faq";
import { InstallSteps } from "./install-steps";

/** Public page: download the Android APK and install it. Opens signed in or out. */
export function GetAppPage() {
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
        <div className="mx-auto max-w-[44rem]">
          <h1 className="text-display text-ink">Get Trace for Android</h1>
          <p className="mt-4 text-body text-ink2">Trace logs your bank payments for you, so you never type them in. Download the app, then follow the steps below. It takes about two minutes.</p>
          <div className="mt-8">
            <DownloadCard />
          </div>
          <section className="mt-14" aria-labelledby="install">
            <h2 id="install" className="text-title2 text-ink">
              How to install
            </h2>
            <div className="mt-6">
              <InstallSteps />
            </div>
          </section>
          <section className="mt-14" aria-labelledby="faq">
            <h2 id="faq" className="text-title2 text-ink">
              Questions
            </h2>
            <div className="mt-4">
              <GetAppFaq />
            </div>
          </section>
        </div>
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
