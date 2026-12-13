import { useQuery, useQueryClient } from "@tanstack/react-query";
import { AuthErrorCode } from "@trace/shared/errors";
import { RESEND_COOLDOWN_SECONDS } from "@trace/shared/schemas/auth";
import { MailCheck } from "lucide-react";
import { useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { parseRetryAfter, waitText } from "@/lib/api-error";
import { authClient } from "@/lib/auth-client";
import { sessionQuery } from "../api/session-query";
import { useCooldown } from "../hooks/use-cooldown";
import { cooldownFromRetryAfter, cooldownKey, formatCountdown } from "../utils/cooldown";

type Status = { kind: "idle" | "sending" } | { kind: "sent" } | { kind: "error"; message: string };

/**
 * A quiet card for people whose email isn't verified yet (ADR 0034). Nothing
 * is blocked; it only offers to send the link again, then counts down the wait
 * before another (utils/cooldown.ts). Hidden once verified.
 */
export function VerifyEmailBanner() {
  const queryClient = useQueryClient();
  const user = useQuery(sessionQuery).data?.user;
  const [status, setStatus] = useState<Status>({ kind: "idle" });
  const cooldown = useCooldown(user && !user.emailVerified ? cooldownKey("verify", user.email) : null);
  if (!user || user.emailVerified) return null;
  const waiting = cooldown.secondsLeft > 0;

  async function resend(email: string) {
    setStatus({ kind: "sending" });
    let error: { code?: string; status?: number } | null;
    let retryAfter: string | null = null;
    try {
      ({ error } = await authClient.sendVerificationEmail({
        email,
        fetchOptions: { onError: ({ response }) => void (retryAfter = response.headers.get("retry-after")) },
      }));
    } catch {
      setStatus({ kind: "error", message: "Couldn't reach Trace. Check your connection and try again." });
      return;
    }
    if (!error) {
      cooldown.start(RESEND_COOLDOWN_SECONDS);
      return setStatus({ kind: "sent" });
    }
    if (error.code === AuthErrorCode.EMAIL_ALREADY_VERIFIED) {
      // Verified in another tab or on the phone: refresh, and the card goes away.
      await queryClient.fetchQuery({ ...sessionQuery, staleTime: 0 });
      return setStatus({ kind: "idle" });
    }
    if (error.status === 429) {
      const seconds = cooldownFromRetryAfter(parseRetryAfter(retryAfter));
      cooldown.start(seconds);
      return setStatus({ kind: "error", message: `That's a few emails already. Check your inbox (and spam). ${waitText(seconds)}` });
    }
    setStatus({ kind: "error", message: "Couldn't send the email. Try again in a minute." });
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
        <Button variant="secondary" size="sm" onClick={() => void resend(user.email)} disabled={status.kind === "sending" || waiting}>
          {status.kind === "sending" ? (
            <>
              <Spinner /> Sending…
            </>
          ) : waiting ? (
            `Resend in ${formatCountdown(cooldown.secondsLeft)}`
          ) : (
            "Resend email"
          )}
        </Button>
      </div>
      {/* Said once when the wait starts and once when it ends; the button's countdown isn't announced every second. */}
      <p role="status" className="sr-only">
        {cooldown.announcement}
      </p>
    </section>
  );
}
