import { Link } from "@tanstack/react-router";
import { ArrowRight } from "lucide-react";
import { HeroCard } from "@/components/brand/hero-card";
import { Button } from "@/components/ui/button";

export function HeroSection({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="relative">
      <div className="page grid grid-cols-1 items-center gap-[clamp(2.5rem,6vw,8rem)] pt-[clamp(3rem,8vw,7rem)] pb-[clamp(4rem,8vw,8rem)] lg:grid-cols-[1.1fr_0.9fr]">
        <div className="animate-in fade-in slide-in-from-bottom-3 duration-700 ease-settle">
          <h1 className="text-display">
            Every rupee
            <br />
            leaves a <span className="text-link">trace</span>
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
              <Button asChild size="lg">
                <Link to="/sign-up">
                  Create your free account <ArrowRight />
                </Link>
              </Button>
            )}
          </div>
        </div>
        <div className="relative mx-auto w-full max-w-[clamp(20rem,36vw,40rem)] animate-in fade-in slide-in-from-bottom-6 delay-150 duration-700 ease-settle fill-mode-both">
          <HeroCard />
        </div>
      </div>
    </section>
  );
}
