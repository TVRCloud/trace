import { Link } from "@tanstack/react-router";
import { ArrowRight, Smartphone } from "lucide-react";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";

/** The two calls to action: sign up (or open Trace) and the Android app page. `onDark` restyles them for the dark bands. */
export function LandingActions({ signedIn, onDark = false, className }: { signedIn: boolean; onDark?: boolean; className?: string }) {
  return (
    <div className={cn("flex flex-col gap-3 sm:flex-row", className)}>
      <Button
        asChild
        size="lg"
        className={cn(onDark && "bg-hero text-on-hero hover:bg-hero/90 focus-visible:ring-white/50")}
      >
        {signedIn ? (
          <Link to="/overview">
            Open Trace <ArrowRight />
          </Link>
        ) : (
          <Link to="/sign-up">
            Get started free <ArrowRight />
          </Link>
        )}
      </Button>
      <Button
        asChild
        size="lg"
        variant="outline"
        className={cn(onDark && "border-white/30 text-white hover:bg-white/10 hover:text-white focus-visible:ring-white/50")}
      >
        <Link to="/get-app">
          <Smartphone /> Get the Android app
        </Link>
      </Button>
    </div>
  );
}
