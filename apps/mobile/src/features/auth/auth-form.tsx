import { zodResolver } from "@hookform/resolvers/zod";
import { radii, space } from "@trace/ui-tokens";
import {
  PASSWORD_MIN,
  type SignInInput,
  type SignUpInput,
  authFormErrors,
  signInSchema,
  signUpSchema,
} from "@trace/shared";
import { router } from "expo-router";
import { CircleAlert } from "lucide-react-native";
import { useRef, useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { KeyboardAvoidingView, Platform, ScrollView, StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { BrandMark } from "@/components/brand-mark";
import { Button } from "@/components/button";
import { Haptics } from "@/components/haptics";
import { Text } from "@/components/text";
import { TextField, type TextFieldRef } from "@/components/text-field";
import { authClient } from "@/lib/auth-client";
import { useTheme } from "@/theme";

// Sign-up and sign-in (new: the original app had Connect with an API key).
// Same rules and messages as the web forms (@trace/shared). After success the
// session updates and the root layout's guard moves to the app.

function FormAlert({ message }: { message?: string }) {
  const { c } = useTheme();
  if (!message) return null;
  return (
    <View style={[styles.alert, { backgroundColor: `${c.expense}1A` }]} accessibilityRole="alert" accessibilityLiveRegion="assertive">
      <CircleAlert size={20} color={c.expense} />
      <Text variant="bodySm" style={{ flex: 1 }}>
        {message}
      </Text>
    </View>
  );
}

function Shell({ title, subtitle, children }: { title: string; subtitle: string; children: React.ReactNode }) {
  const { c } = useTheme();
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: c.bg }]} edges={["top", "bottom"]}>
      <KeyboardAvoidingView style={styles.fill} behavior={Platform.OS === "ios" ? "padding" : undefined}>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
          <View style={styles.header}>
            <BrandMark size={30} />
          </View>
          <Text variant="largeTitle" accessibilityRole="header">
            {title}
          </Text>
          <Text variant="body" tone="ink2" style={{ marginTop: space.s, marginBottom: space.xl }}>
            {subtitle}
          </Text>
          {children}
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

const SIGN_UP_FIELDS = ["name", "email", "password"] as const;
const SIGN_IN_FIELDS = ["email", "password"] as const;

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
      const errors = authFormErrors(error, SIGN_UP_FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof SIGN_UP_FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
      setFormError(errors.form);
      return;
    }
    Haptics.success();
  }

  return (
    <Shell title="Create your account" subtitle="Free, private, and ready in a minute.">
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
    </Shell>
  );
}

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
      const errors = authFormErrors(error, SIGN_IN_FIELDS);
      for (const [name, message] of Object.entries(errors.fields)) {
        form.setError(name as (typeof SIGN_IN_FIELDS)[number], { message: message as string }, { shouldFocus: true });
      }
      setFormError(errors.form);
      return;
    }
    Haptics.success();
  }

  return (
    <Shell title="Welcome back" subtitle="Sign in to see where your money went.">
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
    </Shell>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { flexGrow: 1, paddingHorizontal: space.gutter + 8, paddingBottom: space.l },
  header: { height: 56, justifyContent: "center", marginBottom: space.l },
  fields: { gap: space.l },
  actions: { marginTop: "auto", paddingTop: space.xl, gap: space.s },
  alert: { flexDirection: "row", gap: space.m, alignItems: "flex-start", padding: space.gutter, borderRadius: radii.md },
});
