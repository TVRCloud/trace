import { ShieldCheck } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";

export function PrivacyBand() {
  return (
    <section className="page" aria-labelledby="privacy">
      <HeroSurface className="px-[clamp(1.5rem,6vw,6rem)] py-[clamp(3rem,7vw,7rem)]">
        <ShieldCheck className="size-8 text-[var(--t-fixed-glow-gold)]" aria-hidden="true" />
        <h2 id="privacy" className="mt-5 max-w-2xl text-section text-hero-ink">
          Your messages stay on your phone.
        </h2>
        <p className="mt-5 max-w-[60ch] text-body text-hero-ink2">
          Trace reads bank alerts on your device and keeps only the transaction: amount, merchant, account and time.
          Your SMS inbox is never uploaded, and nothing is sold or shared. Ever.
        </p>
      </HeroSurface>
    </section>
  );
}
