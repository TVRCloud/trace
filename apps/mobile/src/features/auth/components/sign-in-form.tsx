import { zodResolver } from "@hookform/resolvers/zod";
import { space } from "@trace/ui-tokens";
import { type SignInInput, signInSchema } from "@trace/shared";
import { useRef, useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { StyleSheet, View } from "react-native";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { Shake } from "@/components/ui/shake";
import { TextField, type TextFieldRef } from "@/components/ui/text-field";
import { authClient } from "@/lib/auth-client";
import { Haptics } from "@/lib/haptics";
import { applyAuthErrors } from "../utils/apply-auth-errors";
import type { AuthMode } from "./auth-screen";
import { useAuthLook } from "../hooks/use-auth-look";
import { AuthLayout } from "./auth-layout";
import { AuthTitle } from "./auth-title";
import { AuthTopBar } from "./auth-top-bar";
import { ModeLink } from "./mode-link";

const FIELDS = ["email", "password"] as const;

/**
 * Sign in: both fields on one screen, as Monarch, YNAB and Copilot do, so a
 * password manager fills them in one go. After success the session updates
 * and the root layout's guard moves to the app.
 */
export function SignInForm({ email, onEmailChange, onModeChange }: { email: string; onEmailChange: (email: string) => void; onModeChange: (mode: AuthMode) => void }) {
  const dark = useAuthLook() === "dark";
  const [formError, setFormError] = useState<string>();
  const [shake, setShake] = useState(0);
  const passwordRef = useRef<TextFieldRef>(null);
  const form = useForm<SignInInput>({ resolver: zodResolver(signInSchema), defaultValues: { email, password: "" } });
  const submit = () => void form.handleSubmit(onSubmit, () => setShake((n) => n + 1))();

  async function onSubmit(values: SignInInput) {
    setFormError(undefined);
    const { error } = await authClient.signIn.email(values);
    if (error) {
      Haptics.warn();
      setShake((n) => n + 1);
      // Keep what they typed; clear only the password.
      form.setValue("password", "");
      setFormError(applyAuthErrors(form, error, FIELDS));
      return;
    }
    Haptics.success();
  }

  return (
    <AuthLayout
      topBar={<AuthTopBar />}
      actions={
        <>
          <Button label="Sign in" loading={form.formState.isSubmitting} onPress={submit} />
          <ModeLink mode="sign-in" onModeChange={onModeChange} />
        </>
      }
    >
      <AuthTitle title={dark ? "Welcome\nback." : "Welcome back"} subtitle={dark ? "Your ledger is right where you left it." : undefined} />
      <Shake trigger={shake}>
        <View style={styles.fields}>
          <InlineMessage message={formError} warn />
          <Controller
            name="email"
            control={form.control}
            render={({ field, fieldState }) => (
              <TextField
                glass={dark}
                hideLabel={!dark}
                label="Email"
                placeholder="you@example.com"
                value={field.value}
                onChangeText={(v) => {
                  field.onChange(v);
                  onEmailChange(v);
                }}
                onBlur={field.onBlur}
                error={fieldState.error?.message}
                keyboardType="email-address"
                autoCapitalize="none"
                autoComplete="email"
                textContentType="username"
                returnKeyType="next"
                submitBehavior="submit"
                onSubmitEditing={() => passwordRef.current?.focus()}
              />
            )}
          />
          <Controller
            name="password"
            control={form.control}
            render={({ field, fieldState }) => (
              <TextField
                glass={dark}
                hideLabel={!dark}
                ref={passwordRef}
                label="Password"
                placeholder="Your password"
                value={field.value}
                onChangeText={field.onChange}
                onBlur={field.onBlur}
                error={fieldState.error?.message}
                secure
                autoComplete="current-password"
                textContentType="password"
                returnKeyType="go"
                onSubmitEditing={submit}
              />
            )}
          />
        </View>
      </Shake>
    </AuthLayout>
  );
}

const styles = StyleSheet.create({
  fields: { gap: space.m },
});
