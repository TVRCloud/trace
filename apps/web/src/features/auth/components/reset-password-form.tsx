import { zodResolver } from "@hookform/resolvers/zod";
import { authFormErrors } from "@trace/shared/auth-errors";
import { type ResetPasswordInput, resetPasswordSchema } from "@trace/shared/schemas/auth";
import { Lock } from "lucide-react";
import { useState } from "react";
import { Controller, useForm, useWatch } from "react-hook-form";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { isLinkProblem } from "../utils/link-result";
import { AuthField } from "./auth-field";
import { LinkProblem } from "./link-problem";
import { PasswordChecklist } from "./password-checklist";
import { PasswordToggle } from "./password-toggle";
import { ResetDone } from "./reset-done";

const FIELDS = ["password", "confirm"] as const;

/**
 * Sets a new password from an emailed link. A bad, used or old link shows the
 * way to a new one; success signs out every device (the server ends every
 * session) and leads to sign-in.
 */
export function ResetPasswordForm({ token }: { token: string | null }) {
  const [formError, setFormError] = useState<string>();
  const [linkBroken, setLinkBroken] = useState(token === null);
  const [done, setDone] = useState(false);
  const [shake, setShake] = useState(0);
  const [showPassword, setShowPassword] = useState(false);
  const form = useForm<ResetPasswordInput>({
    resolver: zodResolver(resetPasswordSchema),
    defaultValues: { password: "", confirm: "" },
    mode: "onTouched",
  });
  const password = useWatch({ control: form.control, name: "password" });

  async function onSubmit(values: ResetPasswordInput) {
    if (!token) return;
    setFormError(undefined);
    let error: unknown;
    try {
      ({ error } = await authClient.resetPassword({ newPassword: values.password, token }));
    } catch {
      setFormError("Couldn't reach Trace. Check your connection and try again.");
      setShake((n) => n + 1);
      return;
    }
    if (error) {
      if (isLinkProblem((error as { code?: unknown }).code)) {
        setLinkBroken(true);
        return;
      }
      const errors = authFormErrors(error, FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
      setFormError(errors.form);
      setShake((n) => n + 1);
      return;
    }
    setDone(true);
  }

  if (linkBroken) {
    return (
      <LinkProblem
        title="This link doesn't work"
        body="Reset links work for 1 hour, and only once. Ask for a new one and use the newest email."
        action="Get a new link"
        to="/forgot-password"
      />
    );
  }
  if (done) return <ResetDone />;

  return (
    <>
      <div className="mb-8">
        <h1 className="text-large-title">Choose a new password</h1>
        <p className="mt-2 text-body text-ink2">You'll be signed out on every device, then you can sign in with it.</p>
      </div>
      <form onSubmit={form.handleSubmit(onSubmit, () => setShake((n) => n + 1))} noValidate className="flex flex-col gap-6">
        <div key={shake} className={shake ? "animate-[shake_380ms_var(--ease-settle)]" : undefined}>
          <FieldGroup className="gap-5">
            <InlineMessage message={formError} warn />
            <Controller
              name="password"
              control={form.control}
              render={({ field, fieldState }) => (
                <div className="grid gap-3">
                  <AuthField
                    {...field}
                    id="password"
                    label="New password"
                    icon={Lock}
                    type={showPassword ? "text" : "password"}
                    autoComplete="new-password"
                    autoFocus
                    aria-describedby="password-rules"
                    error={fieldState.error?.message}
                    trailing={<PasswordToggle visible={showPassword} onToggle={() => setShowPassword((v) => !v)} />}
                  />
                  <PasswordChecklist id="password-rules" password={password ?? ""} />
                </div>
              )}
            />
            <Controller
              name="confirm"
              control={form.control}
              render={({ field, fieldState }) => (
                <AuthField
                  {...field}
                  id="confirm"
                  label="Type it again"
                  icon={Lock}
                  type={showPassword ? "text" : "password"}
                  autoComplete="new-password"
                  error={fieldState.error?.message}
                />
              )}
            />
          </FieldGroup>
        </div>
        <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
          {form.formState.isSubmitting ? (
            <>
              <Spinner /> Saving…
            </>
          ) : (
            "Save new password"
          )}
        </Button>
      </form>
    </>
  );
}
