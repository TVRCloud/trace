import { useQuery, useQueryClient } from "@tanstack/react-query";
import { AuthErrorCode, ErrorCode } from "@trace/shared";
import { MailCheck } from "lucide-react";
import { useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { sessionQuery } from "../api/session-query";

type Status = { kind: "idle" | "sending" } | { kind: "sent" } | { kind: "error"; message: string };

/**
 * A quiet card for people whose email isn't verified yet (ADR 0034). Nothing
 * is blocked; it only offers to send the link again. Hidden once verified.
 */
export function VerifyEmailBanner() {
  const queryClient = useQueryClient();
  const user = useQuery(sessionQuery).data?.user;
  const [status, setStatus] = useState<Status>({ kind: "idle" });
  if (!user || user.emailVerified) return null;

  async function resend(email: string) {
    setStatus({ kind: "sending" });
    let error: { code?: string } | null;
    try {
      ({ error } = await authClient.sendVerificationEmail({ email }));
    } catch {
      setStatus({ kind: "error", message: "Couldn't reach Trace. Check your connection and try again." });
      return;
    }
    if (!error) return setStatus({ kind: "sent" });
    if (error.code === AuthErrorCode.EMAIL_ALREADY_VERIFIED) {
      // Verified in another tab or on the phone: refresh, and the card goes away.
      await queryClient.fetchQuery({ ...sessionQuery, staleTime: 0 });
      return setStatus({ kind: "idle" });
    }
    setStatus({
      kind: "error",
      message:
        error.code === ErrorCode.RATE_LIMITED
          ? "That's a few emails already. Check your inbox (and spam), or try again in 15 minutes."
          : "Couldn't send the email. Try again in a minute.",
    });
  }

  return (
    <section className="flex flex-col gap-3 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="verify-email">
      <div className="flex items-start gap-3">
        <MailCheck className="mt-0.5 size-5 shrink-0 text-link" aria-hidden="true" />
        <div className="min-w-0">
          <h2 id="verify-email" className="text-headline">
            Verify your email
          </h2>
          <p className="text-footnote text-ink2">
            We sent a link to <span className="break-all text-ink">{user.email}</span>. Verifying it means you can always reset your
            password.
          </p>
        </div>
      </div>
      {status.kind === "sent" ? <InlineMessage message="Sent. Check your inbox, and your spam folder too." /> : null}
      {status.kind === "error" ? <InlineMessage message={status.message} warn /> : null}
      <div>
        <Button variant="secondary" size="sm" onClick={() => void resend(user.email)} disabled={status.kind === "sending"}>
          {status.kind === "sending" ? (
            <>
              <Spinner /> Sending…
            </>
          ) : (
            "Resend email"
          )}
        </Button>
      </div>
    </section>
  );
}
