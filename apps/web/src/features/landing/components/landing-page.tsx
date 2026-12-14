import { ClosingBand } from "./closing-band";
import { FeatureShowcase } from "./feature-showcase";
import { HeroSection } from "./hero-section";
import { HowItWorks } from "./how-it-works";
import { LandingFooter } from "./landing-footer";
import { PrivacySection } from "./privacy-section";

/** The public landing page. `signedIn` swaps the calls to action for "Open Trace". */
export function LandingPage({ signedIn }: { signedIn: boolean }) {
  return (
    <div className="min-h-dvh overflow-x-clip">
      <main>
        <HeroSection signedIn={signedIn} />
        <HowItWorks />
        <FeatureShowcase />
        <PrivacySection />
        <ClosingBand signedIn={signedIn} />
      </main>
      <LandingFooter />
    </div>
  );
}
