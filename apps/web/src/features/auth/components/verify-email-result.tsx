import { useQueryClient } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { CircleCheck } from "lucide-react";
import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { sessionQuery } from "../api/session-query";
import type { VerifyResult } from "../utils/link-result";
import { LinkProblem } from "./link-problem";

/**
 * Where the verification link lands. The link never signs anyone in (ADR 0034:
 * that would let someone who signed up with another person's address pull the
 * owner into their account); a browser that already has a session refreshes it,
 * and "Go to Trace" asks anyone else to sign in.
 */
export function VerifyEmailResult({ result }: { result: VerifyResult }) {
  const queryClient = useQueryClient();
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => {
    if (result !== "verified") return;
    void queryClient.invalidateQueries({ queryKey: sessionQuery.queryKey });
    heading.current?.focus();
  }, [result, queryClient]);

  if (result !== "verified") {
    return (
      <LinkProblem
        title={result === "expired" ? "This link has expired" : "This link doesn't work"}
        body="Verification links work for 24 hours. Sign in and send a new one from Settings."
        action="Go to Settings"
        to="/settings"
      />
    );
  }
  return (
    <div className="flex flex-col gap-6">
      <div>
        <CircleCheck className="mb-4 size-8 text-income" aria-hidden="true" />
        <h1 ref={heading} tabIndex={-1} className="text-large-title outline-none">
          Email verified
        </h1>
        <p className="mt-2 text-body text-ink2">Thanks. If you ever forget your password, we can send a reset link to this address.</p>
      </div>
      <Button asChild size="lg" className="w-full">
        <Link to="/overview">Go to Trace</Link>
      </Button>
    </div>
  );
}
