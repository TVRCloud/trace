import { zodResolver } from "@hookform/resolvers/zod";
import { Link } from "@tanstack/react-router";
import { type ForgotPasswordInput, authFormErrors, forgotPasswordSchema } from "@trace/shared";
import { Mail } from "lucide-react";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { AuthField } from "./auth-field";

const FIELDS = ["email"] as const;

/** The same words whether or not the email has an account, so nobody can use this page to find out. */
export const RESET_SENT_MESSAGE = "If an account exists for that email, a reset link is on its way. It works for 1 hour.";

/** Asks for a reset link. Always answers the same way; only a failure to reach Trace or too many tries say otherwise. */
export function ForgotPasswordForm() {
  const [formError, setFormError] = useState<string>();
  const [sent, setSent] = useState(false);
  const [shake, setShake] = useState(0);
  const form = useForm<ForgotPasswordInput>({ resolver: zodResolver(forgotPasswordSchema), defaultValues: { email: "" } });

  async function onSubmit(values: ForgotPasswordInput) {
    setFormError(undefined);
    let error: unknown;
    try {
      ({ error } = await authClient.requestPasswordReset({ email: values.email }));
    } catch {
      // Keep the email: offline or dropped.
      setFormError("Couldn't reach Trace. Check your connection and try again.");
      setShake((n) => n + 1);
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
      <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
        {form.formState.isSubmitting ? (
          <>
            <Spinner /> Sending…
          </>
        ) : sent ? (
          "Send again"
        ) : (
          "Send reset link"
        )}
      </Button>
      <p className="text-center text-body-sm text-ink2">
        Remembered it?{" "}
        <Link to="/sign-in" className="text-link underline-offset-4 hover:underline">
          Sign in
        </Link>
      </p>
    </form>
  );
}
