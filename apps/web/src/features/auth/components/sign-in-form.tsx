import { zodResolver } from "@hookform/resolvers/zod";
import { useQueryClient } from "@tanstack/react-query";
import { Link, useRouter } from "@tanstack/react-router";
import { type SignInInput, authFormErrors, signInSchema } from "@trace/shared";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { Button } from "@/components/ui/button";
import { Field, FieldError, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { authClient } from "@/lib/auth-client";
import { FormAlert } from "./form-alert";
import { PasswordInput } from "./password-input";
import { safeRedirect } from "@/features/auth/utils/safe-redirect";
import { sessionQuery } from "@/features/auth/api/session-query";

const FIELDS = ["email", "password"] as const;

export function SignInForm({ redirect }: { redirect?: string }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [formError, setFormError] = useState<string>();
  const form = useForm<SignInInput>({
    resolver: zodResolver(signInSchema),
    defaultValues: { email: "", password: "" },
  });

  async function onSubmit(values: SignInInput) {
    setFormError(undefined);
    const { error } = await authClient.signIn.email(values);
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
                autoFocus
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
              <PasswordInput {...field} id="password" autoComplete="current-password" aria-invalid={fieldState.invalid} />
              {fieldState.invalid && <FieldError errors={[fieldState.error]} />}
            </Field>
          )}
        />
      </FieldGroup>
      <Button type="submit" size="lg" className="w-full" disabled={form.formState.isSubmitting}>
        {form.formState.isSubmitting ? (
          <>
            <Spinner /> Signing in…
          </>
        ) : (
          "Sign in"
        )}
      </Button>
      <p className="text-center text-body-sm text-ink2">
        New to Trace?{" "}
        <Link to="/sign-up" search={redirect ? { redirect } : {}} className="font-semibold text-link underline-offset-4 hover:underline">
          Create an account
        </Link>
      </p>
    </form>
  );
}
