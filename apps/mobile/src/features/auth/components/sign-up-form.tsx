import { zodResolver } from "@hookform/resolvers/zod";
import { space } from "@trace/ui-tokens";
import { type SignUpInput, signUpSchema } from "@trace/shared";
import { Lock, Mail, UserRound } from "lucide-react-native";
import { useRef, useState } from "react";
import { Controller, useForm, useWatch } from "react-hook-form";
import { StyleSheet, View } from "react-native";
import { EmberGlow } from "@/components/brand/ember-glow";
import { PinnedActions } from "@/components/layout/pinned-actions";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { Shake } from "@/components/ui/shake";
import { TextField, type TextFieldRef } from "@/components/ui/text-field";
import { authClient } from "@/lib/auth-client";
import { Haptics } from "@/lib/haptics";
import { applyAuthErrors } from "../utils/apply-auth-errors";
import { type AuthMode, AuthHeader } from "./auth-header";
import { PasswordChecklist } from "./password-checklist";
import { TrustList } from "./trust-list";

const FIELDS = ["name", "email", "password"] as const;

/** Create an account: name, email, password, with the password rules ticking live. */
export function SignUpForm({ email, onEmailChange, onModeChange }: { email: string; onEmailChange: (email: string) => void; onModeChange: (mode: AuthMode) => void }) {
  const [formError, setFormError] = useState<string>();
  const [shake, setShake] = useState(0);
  const emailRef = useRef<TextFieldRef>(null);
  const passwordRef = useRef<TextFieldRef>(null);
  const form = useForm<SignUpInput>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { name: "", email, password: "" },
    mode: "onTouched",
  });
  const [password, typedEmail] = useWatch({ control: form.control, name: ["password", "email"] });
  const submit = () => void form.handleSubmit(onSubmit, () => setShake((n) => n + 1))();

  async function onSubmit(values: SignUpInput) {
    setFormError(undefined);
    const { error } = await authClient.signUp.email(values);
    if (error) {
      Haptics.warn();
      setShake((n) => n + 1);
      setFormError(applyAuthErrors(form, error, FIELDS));
      return;
    }
    Haptics.success();
  }

  return (
    <PinnedActions
      background={<EmberGlow />}
      actions={<Button label="Create account" loading={form.formState.isSubmitting} onPress={submit} />}
    >
      <AuthHeader mode="sign-up" onModeChange={onModeChange} />
      <Shake trigger={shake}>
        <View style={styles.fields}>
          <InlineMessage message={formError} warn />
          <Controller
            name="name"
            control={form.control}
            render={({ field, fieldState }) => (
              <TextField
                label="Name"
                icon={UserRound}
                value={field.value}
                onChangeText={field.onChange}
                onBlur={field.onBlur}
                error={fieldState.error?.message}
                autoComplete="name"
                textContentType="name"
                autoCapitalize="words"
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
                icon={Mail}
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
                icon={Lock}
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
            )}
          />
          <PasswordChecklist password={password ?? ""} email={typedEmail ?? ""} />
        </View>
      </Shake>
      <TrustList />
    </PinnedActions>
  );
}

const styles = StyleSheet.create({
  fields: { gap: space.m },
});
