import { Link } from "@tanstack/react-router";
import { ArrowRight, MessageSquareText } from "lucide-react";
import { BrandMark } from "@/components/brand/brand-mark";
import { HeroCard } from "@/components/brand/hero-card";
import { Button } from "@/components/ui/button";

export function HeroSection({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="relative">
      {/* Lamplight: warm ember from the top, as on the mobile onboarding. */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-0 -top-16 -z-10 h-[38rem] bg-[radial-gradient(55%_60%_at_70%_0%,color-mix(in_srgb,var(--t-hero)_22%,transparent),transparent_70%)]"
      />
      <div className="page grid items-center gap-[clamp(2.5rem,6vw,8rem)] pt-[clamp(3rem,8vw,7rem)] pb-[clamp(4rem,8vw,8rem)] lg:grid-cols-[1.1fr_0.9fr]">
        <div className="animate-in fade-in slide-in-from-bottom-3 duration-700 ease-settle">
          <p className="inline-flex items-center gap-2 rounded-full bg-card px-3.5 py-1.5 text-caption text-ink2 ring-1 ring-line2">
            <MessageSquareText className="size-4 text-link" aria-hidden="true" />
            Built for Indian bank alerts
          </p>
          <h1 className="mt-6 text-display">
            Every rupee
            <br />
            leaves a <span className="text-link">trace</span>.
          </h1>
          <p className="mt-6 max-w-[46ch] text-lead text-ink2">
            Trace turns the SMS your bank already sends into a clear picture of where your money goes. No bank logins.
            No typing every chai.
          </p>
          <div className="mt-9 flex flex-col gap-3 sm:flex-row">
            {signedIn ? (
              <Button asChild size="lg">
                <Link to="/overview">
                  Open Trace <ArrowRight />
                </Link>
              </Button>
            ) : (
              <>
                <Button asChild size="lg">
                  <Link to="/sign-up">
                    Create your free account <ArrowRight />
                  </Link>
                </Button>
                <Button asChild size="lg" variant="secondary">
                  <Link to="/sign-in">I have an account</Link>
                </Button>
              </>
            )}
          </div>
        </div>
        <div className="relative mx-auto w-full max-w-[clamp(20rem,36vw,40rem)] animate-in fade-in slide-in-from-bottom-6 delay-150 duration-700 ease-settle fill-mode-both">
          <HeroCard />
          <div className="absolute -bottom-14 -left-8 hidden items-center gap-3 rounded-lg bg-card/90 p-3 pr-4 shadow-[0_18px_40px_-18px_rgb(0_0_0/0.35)] ring-1 ring-line2 backdrop-blur-md sm:flex">
            <BrandMark className="size-9" />
            <div>
              <p className="text-caption font-semibold text-ink">Payment captured</p>
              <p className="text-caption2 text-ink2">₹412 at Swiggy · HDFC ···4821</p>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
