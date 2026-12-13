import { zodResolver } from "@hookform/resolvers/zod";
import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { authFormErrors } from "@trace/shared/auth-errors";
import { type SignUpInput, signUpSchema } from "@trace/shared/schemas/auth";
import { Lock, Mail, UserRound } from "lucide-react";
import { useState } from "react";
import { Controller, useForm, useWatch } from "react-hook-form";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { sessionQuery } from "../api/session-query";
import { safeRedirect } from "../utils/safe-redirect";
import { AuthField } from "./auth-field";
import { PasswordChecklist } from "./password-checklist";
import { PasswordToggle } from "./password-toggle";
import { LegalConsent } from "./legal-consent";
import { TrustList } from "./trust-list";

const FIELDS = ["name", "email", "password"] as const;

export function SignUpForm({ redirect }: { redirect?: string }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [formError, setFormError] = useState<string>();
  const [shake, setShake] = useState(0);
  const [showPassword, setShowPassword] = useState(false);
  const form = useForm<SignUpInput>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { name: "", email: "", password: "" },
    mode: "onTouched",
  });
  const [password, email] = useWatch({ control: form.control, name: ["password", "email"] });

  async function onSubmit(values: SignUpInput) {
    setFormError(undefined);
    let error: unknown;
    try {
      ({ error } = await authClient.signUp.email(values));
    } catch {
      // No answer at all (offline, dropped): say so instead of "Failed to fetch". Keep every field.
      setFormError("Couldn't reach Trace. Check your connection and try again.");
      setShake((n) => n + 1);
      return;
    }
    if (error) {
      const errors = authFormErrors(error, FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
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
            <InlineMessage message={formError} warn />
            <Controller
              name="name"
              control={form.control}
              render={({ field, fieldState }) => (
                <AuthField
                  {...field}
                  id="name"
                  label="Name"
                  icon={UserRound}
                  autoComplete="name"
                  autoFocus
                  placeholder="Your name"
                  error={fieldState.error?.message}
                />
              )}
            />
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
                  placeholder="name@example.com"
                  error={fieldState.error?.message}
                />
              )}
            />
            <Controller
              name="password"
              control={form.control}
              render={({ field, fieldState }) => (
                <div className="grid gap-3">
                  <AuthField
                    {...field}
                    id="password"
                    label="Password"
                    icon={Lock}
                    type={showPassword ? "text" : "password"}
                    autoComplete="new-password"
                    aria-describedby="password-rules"
                    error={fieldState.error?.message}
                    trailing={<PasswordToggle visible={showPassword} onToggle={() => setShowPassword((v) => !v)} />}
                  />
                  <PasswordChecklist id="password-rules" password={password ?? ""} email={email ?? ""} />
                </div>
              )}
            />
          </FieldGroup>
        </div>
        <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
          {form.formState.isSubmitting ? (
            <>
              <Spinner /> Creating your account…
            </>
          ) : (
            "Create account"
          )}
        </Button>
        <LegalConsent />
      </form>
      <TrustList />
    </>
  );
}
