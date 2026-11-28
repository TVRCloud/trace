import { ShieldCheck } from "lucide-react";

export function PrivacyBand() {
  return (
    <section className="page" aria-labelledby="privacy">
      <div
        className="relative isolate overflow-hidden rounded-xl px-[clamp(1.5rem,6vw,6rem)] py-[clamp(3rem,7vw,7rem)] text-hero-ink"
        style={{ background: "linear-gradient(160deg, var(--t-hero-from), var(--t-hero-to))" }}
      >
        <div
          aria-hidden="true"
          className="absolute inset-0 -z-10 bg-[radial-gradient(60%_80%_at_100%_100%,color-mix(in_srgb,var(--t-fixed-glow-ember)_35%,transparent),transparent_70%),radial-gradient(50%_60%_at_0%_0%,color-mix(in_srgb,var(--t-fixed-glow-slate)_35%,transparent),transparent_70%)]"
        />
        <ShieldCheck className="size-8 text-[var(--t-fixed-glow-gold)]" aria-hidden="true" />
        <h2 id="privacy" className="mt-5 max-w-2xl text-section text-hero-ink">
          Your messages stay on your phone.
        </h2>
        <p className="mt-5 max-w-[60ch] text-body text-hero-ink2">
          Trace reads bank alerts on your device and keeps only the transaction: amount, merchant, account and time.
          Your SMS inbox is never uploaded, and nothing is sold or shared. Ever.
        </p>
      </div>
    </section>
  );
}
