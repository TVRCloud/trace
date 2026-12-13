import { zodResolver } from "@hookform/resolvers/zod";
import { Link } from "@tanstack/react-router";
import { authFormErrors } from "@trace/shared/auth-errors";
import { type ForgotPasswordInput, RESEND_COOLDOWN_SECONDS, forgotPasswordSchema } from "@trace/shared/schemas/auth";
import { Mail } from "lucide-react";
import { useState } from "react";
import { Controller, useForm, useWatch } from "react-hook-form";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { Spinner } from "@/components/ui/spinner";
import { parseRetryAfter, waitText } from "@/lib/api-error";
import { authClient } from "@/lib/auth-client";
import { useCooldown } from "../hooks/use-cooldown";
import { cooldownFromRetryAfter, cooldownKey, formatCountdown } from "../utils/cooldown";
import { AuthField } from "./auth-field";

const FIELDS = ["email"] as const;

/** The same words whether or not the email has an account, so nobody can use this page to find out. */
export const RESET_SENT_MESSAGE = "If an account exists for that email, a reset link is on its way. It works for 1 hour.";

/**
 * Asks for a reset link. Always answers the same way; only a failure to reach Trace or too many tries say otherwise.
 * After a send (or a 429) the button counts down the wait before another, per email (utils/cooldown.ts).
 */
export function ForgotPasswordForm() {
  const [formError, setFormError] = useState<string>();
  const [sent, setSent] = useState(false);
  const [shake, setShake] = useState(0);
  const form = useForm<ForgotPasswordInput>({ resolver: zodResolver(forgotPasswordSchema), defaultValues: { email: "" } });
  const cooldown = useCooldown(cooldownKey("reset", useWatch({ control: form.control, name: "email" })));
  const waiting = cooldown.secondsLeft > 0;

  async function onSubmit(values: ForgotPasswordInput) {
    setFormError(undefined);
    let error: { status?: number } | null;
    let retryAfter: string | null = null;
    try {
      ({ error } = await authClient.requestPasswordReset({
        email: values.email,
        fetchOptions: { onError: ({ response }) => void (retryAfter = response.headers.get("retry-after")) },
      }));
    } catch {
      // Keep the email: offline or dropped.
      setFormError("Couldn't reach Trace. Check your connection and try again.");
      setShake((n) => n + 1);
      return;
    }
    if (error?.status === 429) {
      const seconds = cooldownFromRetryAfter(parseRetryAfter(retryAfter));
      cooldown.start(seconds);
      setFormError(`Too many tries. ${waitText(seconds)}`);
      return;
    }
    if (error) {
      const errors = authFormErrors(error, FIELDS);
      if (errors.fields.email) form.setError("email", { message: errors.fields.email }, { shouldFocus: true });
      setFormError(errors.form);
      setShake((n) => n + 1);
      return;
    }
    setSent(true);
    cooldown.start(RESEND_COOLDOWN_SECONDS);
  }

  return (
    <form onSubmit={form.handleSubmit(onSubmit, () => setShake((n) => n + 1))} noValidate className="flex flex-col gap-6">
      <div key={shake} className={shake ? "animate-[shake_380ms_var(--ease-settle)]" : undefined}>
        <FieldGroup className="gap-5">
          <InlineMessage message={formError} warn />
          <InlineMessage message={sent && !formError ? RESET_SENT_MESSAGE : undefined} />
          <Controller
            name="email"
            control={form.control}
            render={({ field, fieldState }) => (
              <AuthField
                {...field}
                id="email"
                label="Email"
                icon={Mail}
                type="email"
                inputMode="email"
                autoComplete="username"
                autoFocus
                placeholder="name@example.com"
                error={fieldState.error?.message}
              />
            )}
          />
        </FieldGroup>
      </div>
      <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting || waiting}>
        {form.formState.isSubmitting ? (
          <>
            <Spinner /> Sending…
          </>
        ) : waiting ? (
          `Resend in ${formatCountdown(cooldown.secondsLeft)}`
        ) : sent ? (
          "Send again"
        ) : (
          "Send reset link"
        )}
      </Button>
      {/* Said once when the wait starts and once when it ends; the button's countdown isn't announced every second. */}
      <p role="status" className="sr-only">
        {cooldown.announcement}
      </p>
      <p className="text-center text-body-sm text-ink2">
        Remembered it?{" "}
        <Link to="/sign-in" className="text-link underline-offset-4 hover:underline">
          Sign in
        </Link>
      </p>
    </form>
  );
}
