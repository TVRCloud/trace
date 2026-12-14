import { MarketingFrame } from "@/components/marketing/marketing-frame";
import { HeroScene } from "./hero-scene";
import { LandingActions } from "./landing-actions";
import { LandingNav } from "./landing-nav";

/**
 * A large rounded frame on a soft ember and sea-green wash: nav on top, the
 * headline centred beside Trace's own screens, a dark band at the foot.
 * On a wide, tall enough window the whole frame fits the first screen.
 * On a phone the headline and the buttons come first, then the screens.
 */
export function HeroSection({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="mx-auto w-full max-w-[120rem] p-[var(--frame-gap)] [--frame-gap:clamp(0.75rem,2vw,1.5rem)]">
      <MarketingFrame className="fit-hero flex flex-col">
        <LandingNav signedIn={signedIn} />
        <div className="grid min-h-0 flex-1 grid-cols-1 gap-x-[clamp(1rem,3vw,4rem)] gap-y-[clamp(1.5rem,4vw,3rem)] px-[clamp(1rem,3vw,3.5rem)] pt-[clamp(1.5rem,4vw,3rem)] lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)] lg:grid-rows-[minmax(0,1fr)] lg:pt-0">
          <div className="lg:self-center">
            <h1 className="text-display text-ink">Your money, logged by itself.</h1>
            <p className="mt-5 max-w-[40ch] text-lead text-ink2">
              Trace reads your bank SMS and turns each payment into a logged expense, then tells you what is left to spend today.
            </p>
            <LandingActions signedIn={signedIn} className="mt-8 lg:hidden" />
          </div>
          <HeroScene />
        </div>
        <div className="mt-[clamp(1rem,2vw,2rem)] flex flex-col items-start justify-between gap-6 bg-brand-1 px-[clamp(1.25rem,3.5vw,3.5rem)] py-[clamp(1.25rem,2.2vw,2rem)] text-white lg:flex-row lg:items-center">
          <LandingActions signedIn={signedIn} onDark className="hidden lg:flex" />
          <p className="max-w-[52ch] text-body text-white/80 lg:text-end">
            Free for everyone in India, on the web and on Android. No ads, no bank logins, and you can delete your account whenever you like.
          </p>
        </div>
      </MarketingFrame>
    </section>
  );
}
