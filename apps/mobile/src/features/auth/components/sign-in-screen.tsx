import { type SignInInput, signInSchema } from "@trace/shared";
import { zodResolver } from "@hookform/resolvers/zod";
import { space } from "@trace/ui-tokens";
import { router } from "expo-router";
import { useRef, useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { StyleSheet, View } from "react-native";
import { Button } from "@/components/ui/button";
import { TextField, type TextFieldRef } from "@/components/ui/text-field";
import { authClient } from "@/lib/auth-client";
import { Haptics } from "@/lib/haptics";
import { applyAuthErrors } from "../utils/apply-auth-errors";
import { AuthShell } from "./auth-shell";
import { FormAlert } from "./form-alert";

/** Sign-in. After success the session updates and the root layout's guard moves to the app. */
const FIELDS = ["email", "password"] as const;

export function SignInScreen() {
  const [formError, setFormError] = useState<string>();
  const passwordRef = useRef<TextFieldRef>(null);
  const form = useForm<SignInInput>({
    resolver: zodResolver(signInSchema),
    defaultValues: { email: "", password: "" },
  });

  const submit = () => void form.handleSubmit(onSubmit)();

  async function onSubmit(values: SignInInput) {
    setFormError(undefined);
    const { error } = await authClient.signIn.email(values);
    if (error) {
      Haptics.warn();
      setFormError(applyAuthErrors(form, error, FIELDS));
      return;
    }
    Haptics.success();
  }

  return (
    <AuthShell title="Welcome back" subtitle="Sign in to see where your money went.">
      <View style={styles.fields}>
        <FormAlert message={formError} />
        <Controller
          name="email"
          control={form.control}
          render={({ field, fieldState }) => (
            <TextField
              label="Email"
              value={field.value}
              onChangeText={field.onChange}
              onBlur={field.onBlur}
              error={fieldState.error?.message}
              placeholder="name@example.com"
              keyboardType="email-address"
              autoCapitalize="none"
              autoComplete="email"
              textContentType="emailAddress"
              returnKeyType="next"
              onSubmitEditing={() => passwordRef.current?.focus()}
            />
          )}
        />
        <Controller
          name="password"
          control={form.control}
          render={({ field, fieldState }) => (
            <TextField
              ref={passwordRef}
              label="Password"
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
      <View style={styles.actions}>
        <Button label="Sign in" loading={form.formState.isSubmitting} onPress={submit} />
        <Button variant="text" label="Create an account" onPress={() => router.replace("/sign-up")} />
      </View>
    </AuthShell>
  );
}

const styles = StyleSheet.create({
  fields: { gap: space.l },
  actions: { marginTop: "auto", paddingTop: space.xl, gap: space.s },
});
