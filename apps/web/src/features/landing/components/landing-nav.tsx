import { Link } from "@tanstack/react-router";
import { BrandLockup } from "@/components/brand/brand-mark";
import { ThemeToggle } from "@/components/theme/theme-toggle";
import { Button } from "@/components/ui/button";

const linkClass = "rounded-full px-3 py-2 text-subhead text-ink2 outline-none transition-colors hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40";

/** Minimal nav inside the hero frame: logo, four links, sign in and one dark pill. */
export function LandingNav({ signedIn }: { signedIn: boolean }) {
  return (
    <nav className="flex items-center justify-between gap-3 px-[clamp(1rem,2.5vw,2.5rem)] py-[clamp(0.75rem,1.6vw,1.5rem)]" aria-label="Main">
      <Link to="/" aria-label="Trace home" className="rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
        <BrandLockup />
      </Link>
      <div className="hidden items-center md:flex">
        <a href="#features" className={linkClass}>Features</a>
        <a href="#how" className={linkClass}>How it works</a>
        <a href="#privacy" className={linkClass}>Privacy</a>
        <Link to="/get-app" className={linkClass}>Get the app</Link>
      </div>
      <div className="flex items-center gap-1 sm:gap-2">
        <ThemeToggle />
        {signedIn ? (
          <Button asChild>
            <Link to="/overview">Open Trace</Link>
          </Button>
        ) : (
          <>
            <Link to="/sign-in" className={`${linkClass} hidden sm:inline-block`}>Sign in</Link>
            <Button asChild>
              <Link to="/sign-up">Get started</Link>
            </Button>
          </>
        )}
      </div>
    </nav>
  );
}
