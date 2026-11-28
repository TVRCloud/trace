import { Link } from "@tanstack/react-router";
import { ArrowRight } from "lucide-react";
import { BrandMark } from "@/components/brand/brand-mark";
import { Button } from "@/components/ui/button";

export function FinalCta({ signedIn }: { signedIn: boolean }) {
  return (
    <section className="page py-[clamp(4rem,9vw,9rem)] text-center">
      <BrandMark className="mx-auto size-16" />
      <h2 className="mx-auto mt-6 max-w-xl text-section">
        See where it all goes.
      </h2>
      <p className="mx-auto mt-4 max-w-md text-body text-ink2">Free to use. Set up in a minute.</p>
      <div className="mt-8 flex justify-center">
        <Button asChild size="lg">
          {signedIn ? (
            <Link to="/overview">
              Open Trace <ArrowRight />
            </Link>
          ) : (
            <Link to="/sign-up">
              Create your free account <ArrowRight />
            </Link>
          )}
        </Button>
      </div>
    </section>
  );
}
