import { Link } from "@tanstack/react-router";
import { CircleCheck } from "lucide-react";
import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";

/** Success screen: says what happened and what's next, focus on its heading (states.md 10). */
export function ResetDone() {
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => heading.current?.focus(), []);
  return (
    <div className="flex flex-col gap-6">
      <div>
        <CircleCheck className="mb-4 size-8 text-income" aria-hidden="true" />
        <h1 ref={heading} tabIndex={-1} className="text-large-title outline-none">
          Password changed
        </h1>
        <p className="mt-2 text-body text-ink2">You're signed out on every device. Sign in with your new password.</p>
      </div>
      <Button asChild size="lg" className="w-full">
        <Link to="/sign-in">Sign in</Link>
      </Button>
    </div>
  );
}
