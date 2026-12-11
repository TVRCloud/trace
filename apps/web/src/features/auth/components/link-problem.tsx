import { Link } from "@tanstack/react-router";
import { CircleAlert } from "lucide-react";
import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";

/**
 * An email link that can't be used (wrong, already used, or too old): what
 * happened and the one way forward. Focus moves to the heading (states.md 3).
 */
export function LinkProblem({ title, body, action, to }: { title: string; body: string; action: string; to: "/forgot-password" | "/sign-in" | "/settings" }) {
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => heading.current?.focus(), []);
  return (
    <div className="flex flex-col gap-6">
      <div>
        <CircleAlert className="mb-4 size-8 text-ink2" aria-hidden="true" />
        <h1 ref={heading} tabIndex={-1} className="text-large-title outline-none">
          {title}
        </h1>
        <p className="mt-2 text-body text-ink2">{body}</p>
      </div>
      <Button asChild size="lg" className="w-full">
        <Link to={to}>{action}</Link>
      </Button>
    </div>
  );
}
