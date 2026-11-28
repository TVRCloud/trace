import { FeatureGrid } from "./feature-grid";
import { FinalCta } from "./final-cta";
import { HeroSection } from "./hero-section";
import { HowItWorks } from "./how-it-works";
import { LandingFooter } from "./landing-footer";
import { LandingNav } from "./landing-nav";
import { PrivacyBand } from "./privacy-band";

/** The public landing page. `signedIn` swaps the calls to action for "Open Trace". */
export function LandingPage({ signedIn }: { signedIn: boolean }) {
  return (
    <div className="min-h-dvh overflow-x-clip">
      <LandingNav signedIn={signedIn} />
      <main>
        <HeroSection signedIn={signedIn} />
        <HowItWorks />
        <FeatureGrid />
        <PrivacyBand />
        <FinalCta signedIn={signedIn} />
      </main>
      <LandingFooter />
    </div>
  );
}
