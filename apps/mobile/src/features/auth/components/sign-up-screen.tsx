import { PASSWORD_MIN, type SignUpInput, signUpSchema } from "@trace/shared";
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
import { Text } from "@/components/ui/text";

/** Sign-up (new: the original app had Connect with an API key). Same rules and messages as the web form. */
const FIELDS = ["name", "email", "password"] as const;

export function SignUpScreen() {
  const [formError, setFormError] = useState<string>();
  const emailRef = useRef<TextFieldRef>(null);
  const passwordRef = useRef<TextFieldRef>(null);
  const form = useForm<SignUpInput>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { name: "", email: "", password: "" },
    mode: "onTouched",
  });

  const submit = () => void form.handleSubmit(onSubmit)();

  async function onSubmit(values: SignUpInput) {
    setFormError(undefined);
    const { error } = await authClient.signUp.email(values);
    if (error) {
      Haptics.warn();
      setFormError(applyAuthErrors(form, error, FIELDS));
      return;
    }
    Haptics.success();
  }

  return (
    <AuthShell title="Create your account" subtitle="Free, private, and ready in a minute.">
      <View style={styles.fields}>
        <FormAlert message={formError} />
        <Controller
          name="name"
          control={form.control}
          render={({ field, fieldState }) => (
            <TextField
              label="Name"
              value={field.value}
              onChangeText={field.onChange}
              onBlur={field.onBlur}
              error={fieldState.error?.message}
              placeholder="What should we call you?"
              autoComplete="name"
              textContentType="name"
              returnKeyType="next"
              onSubmitEditing={() => emailRef.current?.focus()}
            />
          )}
        />
        <Controller
          name="email"
          control={form.control}
          render={({ field, fieldState }) => (
            <TextField
              ref={emailRef}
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
            <View style={{ gap: space.s }}>
              <TextField
                ref={passwordRef}
                label="Password"
                value={field.value}
                onChangeText={field.onChange}
                onBlur={field.onBlur}
                error={fieldState.error?.message}
                secure
                autoComplete="new-password"
                textContentType="newPassword"
                returnKeyType="go"
                onSubmitEditing={submit}
              />
              {!fieldState.error && (
                <Text variant="footnote" tone="ink3">
                  At least {PASSWORD_MIN} characters. A short sentence works well.
                </Text>
              )}
            </View>
          )}
        />
      </View>
      <View style={styles.actions}>
        <Button label="Create account" loading={form.formState.isSubmitting} onPress={submit} />
        <Button variant="text" label="I already have an account" onPress={() => router.replace("/sign-in")} />
      </View>
    </AuthShell>
  );
}

const styles = StyleSheet.create({
  fields: { gap: space.l },
  actions: { marginTop: "auto", paddingTop: space.xl, gap: space.s },
});
