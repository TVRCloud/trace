import { BrandMark } from "@/components/brand/brand-mark";
import { LandingActions } from "./landing-actions";
import { OrbitLines } from "@/components/marketing/orbit-lines";

/** The last call to action: a dark band that echoes the hero's. */
export function ClosingBand({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="page pb-[clamp(2rem,5vw,4rem)]" aria-labelledby="closing-title">
      <div className="relative isolate overflow-hidden rounded-[clamp(1.5rem,3vw,2.75rem)] bg-brand-1 p-[clamp(1.5rem,5vw,5rem)] text-white">
        <OrbitLines className="-z-10 min-w-[40rem] opacity-60 [&_g]:stroke-white/20" />
        <BrandMark className="size-12" />
        <h2 id="closing-title" className="mt-6 max-w-[14ch] text-section text-white">
          See where it all goes.
        </h2>
        <p className="mt-4 max-w-[40ch] text-body text-white/80">Free to use, on the web and on Android. Set up in a minute.</p>
        <LandingActions signedIn={signedIn} onDark className="mt-8" />
      </div>
    </section>
  );
}
