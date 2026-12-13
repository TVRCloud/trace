import { zodResolver } from "@hookform/resolvers/zod";
import { useQueryClient } from "@tanstack/react-query";
import { Link, useRouter } from "@tanstack/react-router";
import { authFormErrors } from "@trace/shared/auth-errors";
import { type SignInInput, signInSchema } from "@trace/shared/schemas/auth";
import { Lock, Mail } from "lucide-react";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { sessionQuery } from "../api/session-query";
import { forgetWaitingSaves, useSessionEndedNotice } from "../hooks/use-session-ended-notice";
import { safeRedirect } from "../utils/safe-redirect";
import { AuthField } from "./auth-field";
import { PasswordToggle } from "./password-toggle";
import { TrustList } from "./trust-list";

const FIELDS = ["email", "password"] as const;

export function SignInForm({ redirect }: { redirect?: string }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [formError, setFormError] = useState<string>();
  const [shake, setShake] = useState(0);
  const [showPassword, setShowPassword] = useState(false);
  const endedNotice = useSessionEndedNotice();
  const form = useForm<SignInInput>({ resolver: zodResolver(signInSchema), defaultValues: { email: "", password: "" } });

  async function onSubmit(values: SignInInput) {
    setFormError(undefined);
    let error: unknown;
    try {
      ({ error } = await authClient.signIn.email(values));
    } catch {
      // No answer at all (offline, dropped): say so instead of "Failed to fetch". Keep both fields.
      setFormError("Couldn't reach Trace. Check your connection and try again.");
      setShake((n) => n + 1);
      return;
    }
    if (error) {
      const errors = authFormErrors(error, FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
      // Keep the email; clear only the password.
      form.setValue("password", "");
      setFormError(errors.form);
      setShake((n) => n + 1);
      return;
    }
    // Refetch now: the guard on the app routes reads the cache, which still says "signed out".
    await queryClient.fetchQuery({ ...sessionQuery, staleTime: 0 });
    router.history.push(safeRedirect(redirect));
  }

  return (
    <>
      <form onSubmit={form.handleSubmit(onSubmit, () => setShake((n) => n + 1))} noValidate className="flex flex-col gap-6">
        <div key={shake} className={shake ? "animate-[shake_380ms_var(--ease-settle)]" : undefined}>
          <FieldGroup className="gap-5">
            <InlineMessage message={formError ?? endedNotice} warn />
            {endedNotice && !formError ? (
              <Button type="button" variant="link" className="h-auto justify-start p-0" onClick={forgetWaitingSaves}>
                Forget waiting saves
              </Button>
            ) : null}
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
            <Controller
              name="password"
              control={form.control}
              render={({ field, fieldState }) => (
                <AuthField
                  {...field}
                  id="password"
                  label="Password"
                  icon={Lock}
                  type={showPassword ? "text" : "password"}
                  autoComplete="current-password"
                  error={fieldState.error?.message}
                  trailing={<PasswordToggle visible={showPassword} onToggle={() => setShowPassword((v) => !v)} />}
                />
              )}
            />
            <Link to="/forgot-password" className="-mt-2 self-end rounded-sm text-body-sm text-link underline-offset-4 outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
              Forgot password?
            </Link>
          </FieldGroup>
        </div>
        <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
          {form.formState.isSubmitting ? (
            <>
              <Spinner /> Signing in…
            </>
          ) : (
            "Sign in"
          )}
        </Button>
      </form>
      <TrustList />
    </>
  );
}
