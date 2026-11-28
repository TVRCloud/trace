import { zodResolver } from "@hookform/resolvers/zod";
import { useQueryClient } from "@tanstack/react-query";
import { Link, useRouter } from "@tanstack/react-router";
import { PASSWORD_MIN, type SignUpInput, authFormErrors, signUpSchema } from "@trace/shared";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { Button } from "@/components/ui/button";
import { Field, FieldDescription, FieldError, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { FormAlert } from "./form-alert";
import { PasswordInput } from "./password-input";
import { safeRedirect } from "@/features/auth/utils/safe-redirect";
import { sessionQuery } from "@/features/auth/api/session-query";

const FIELDS = ["name", "email", "password"] as const;

export function SignUpForm({ redirect }: { redirect?: string }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [formError, setFormError] = useState<string>();
  const form = useForm<SignUpInput>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { name: "", email: "", password: "" },
    mode: "onTouched",
  });

  async function onSubmit(values: SignUpInput) {
    setFormError(undefined);
    const { error } = await authClient.signUp.email(values);
    if (error) {
      const errors = authFormErrors(error, FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
      setFormError(errors.form);
      return;
    }
    // Refetch now: the guard on /app reads the cache, which still says "signed out".
    await queryClient.fetchQuery({ ...sessionQuery, staleTime: 0 });
    router.history.push(safeRedirect(redirect));
  }

  return (
    <form onSubmit={form.handleSubmit(onSubmit)} noValidate className="flex flex-col gap-6">
      <FormAlert message={formError} />
      <FieldGroup className="gap-5">
        <Controller
          name="name"
          control={form.control}
          render={({ field, fieldState }) => (
            <Field data-invalid={fieldState.invalid}>
              <FieldLabel htmlFor="name">Name</FieldLabel>
              <Input {...field} id="name" autoComplete="name" autoFocus placeholder="What should we call you?" aria-invalid={fieldState.invalid} />
              {fieldState.invalid && <FieldError errors={[fieldState.error]} />}
            </Field>
          )}
        />
        <Controller
          name="email"
          control={form.control}
          render={({ field, fieldState }) => (
            <Field data-invalid={fieldState.invalid}>
              <FieldLabel htmlFor="email">Email</FieldLabel>
              <Input
                {...field}
                id="email"
                type="email"
                inputMode="email"
                autoComplete="email"
                placeholder="name@example.com"
                aria-invalid={fieldState.invalid}
              />
              {fieldState.invalid && <FieldError errors={[fieldState.error]} />}
            </Field>
          )}
        />
        <Controller
          name="password"
          control={form.control}
          render={({ field, fieldState }) => (
            <Field data-invalid={fieldState.invalid}>
              <FieldLabel htmlFor="password">Password</FieldLabel>
              <PasswordInput
                {...field}
                id="password"
                autoComplete="new-password"
                aria-invalid={fieldState.invalid}
                aria-describedby="password-hint"
              />
              {fieldState.invalid ? (
                <FieldError errors={[fieldState.error]} />
              ) : (
                <FieldDescription id="password-hint">At least {PASSWORD_MIN} characters. A short sentence works well.</FieldDescription>
              )}
            </Field>
          )}
        />
      </FieldGroup>
      <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
        {form.formState.isSubmitting ? (
          <>
            <Spinner /> Creating your account…
          </>
        ) : (
          "Create account"
        )}
      </Button>
      <p className="text-center text-body-sm text-ink2">
        Already have an account?{" "}
        <Link to="/sign-in" search={redirect ? { redirect } : {}} className="font-semibold text-link underline-offset-4 hover:underline">
          Sign in
        </Link>
      </p>
    </form>
  );
}
