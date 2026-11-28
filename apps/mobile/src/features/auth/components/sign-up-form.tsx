import { zodResolver } from "@hookform/resolvers/zod";
import { space } from "@trace/ui-tokens";
import { PASSWORD_MIN, type SignUpInput, signUpSchema } from "@trace/shared";
import { useEffect, useState } from "react";
import { Controller, useForm, useWatch } from "react-hook-form";
import { BackHandler, StyleSheet, View } from "react-native";
import Animated, { FadeInLeft, FadeInRight } from "react-native-reanimated";
import { PinnedActions } from "@/components/layout/pinned-actions";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { Shake } from "@/components/ui/shake";
import { TextField } from "@/components/ui/text-field";
import { authClient } from "@/lib/auth-client";
import { Haptics } from "@/lib/haptics";
import { checkEmailAvailable } from "../api/check-email";
import { applyAuthErrors } from "../utils/apply-auth-errors";
import { firstErrorStep, SIGN_UP_STEPS } from "../utils/sign-up-steps";
import type { AuthMode } from "./auth-screen";
import { AuthBackdrop } from "./auth-backdrop";
import { AuthPanel } from "./auth-panel";
import { AuthTitle } from "./auth-title";
import { AuthTopBar } from "./auth-top-bar";
import { AuthVisual } from "./auth-visual";
import { ModeLink } from "./mode-link";
import { PasswordChecklist } from "./password-checklist";

const FIELDS = ["name", "email", "password"] as const;
const FIELD_TEXT = {
  name: { label: "Name", placeholder: "Your first name" },
  email: { label: "Email", placeholder: "you@example.com" },
  password: { label: "Password", placeholder: `At least ${PASSWORD_MIN} characters` },
} as const;
const LAST = SIGN_UP_STEPS.length - 1;

/**
 * Create an account one question at a time (name, email, password), as
 * Copilot Money and Monzo do: one big question, one field, Continue above the
 * keyboard. A server error sends the person back to the step it belongs to.
 */
export function SignUpForm({ email, onEmailChange, onModeChange }: { email: string; onEmailChange: (email: string) => void; onModeChange: (mode: AuthMode) => void }) {
  const [step, setStep] = useState(0);
  const [forward, setForward] = useState(true);
  const [formError, setFormError] = useState<string>();
  const [shake, setShake] = useState(0);
  const [checking, setChecking] = useState(false);
  const [emailTaken, setEmailTaken] = useState(false);
  const form = useForm<SignUpInput>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { name: "", email, password: "" },
    mode: "onTouched",
  });
  const [password, typedEmail] = useWatch({ control: form.control, name: ["password", "email"] });
  const current = SIGN_UP_STEPS[step]!;

  const go = (to: number) => {
    setForward(to > step);
    setStep(to);
  };
  const back = step > 0 ? () => go(step - 1) : undefined;

  // Android back steps back through the flow before leaving it.
  useEffect(() => {
    if (step === 0) return;
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      setForward(false);
      setStep(step - 1);
      return true;
    });
    return () => sub.remove();
  }, [step]);

  const fail = () => {
    Haptics.warn();
    setShake((n) => n + 1);
  };

  async function next() {
    setFormError(undefined);
    setEmailTaken(false);
    if (!(await form.trigger(current.field))) return fail();
    if (current.field === "email") {
      setChecking(true);
      const available = await checkEmailAvailable(form.getValues("email").trim());
      setChecking(false);
      if (available === false) {
        form.setError("email", { message: "An account with this email already exists." });
        setEmailTaken(true);
        return fail();
      }
    }
    if (step < LAST) return go(step + 1);
    void form.handleSubmit(onSubmit, (errors) => {
      fail();
      const to = firstErrorStep(Object.keys(errors));
      if (to !== undefined && to !== step) go(to);
    })();
  }

  async function onSubmit(values: SignUpInput) {
    const { error } = await authClient.signUp.email(values);
    if (error) {
      fail();
      const message = applyAuthErrors(form, error, FIELDS);
      setFormError(message);
      const to = firstErrorStep(FIELDS.filter((f) => form.getFieldState(f).invalid));
      if (form.getFieldState("email").invalid) setEmailTaken(true);
      if (to !== undefined && to !== step) go(to);
      return;
    }
    Haptics.success();
  }

  return (
    <PinnedActions
      background={<AuthBackdrop />}
      actions={
        <>
          <Button label={step === LAST ? "Create account" : "Continue"} loading={checking || form.formState.isSubmitting} onPress={() => void next()} />
          {emailTaken && current.field === "email" ? (
            <Button variant="secondary" label="Sign in with this email" onPress={() => onModeChange("sign-in")} />
          ) : null}
          {step === 0 ? <ModeLink mode="sign-up" onModeChange={onModeChange} /> : null}
        </>
      }
    >
      <AuthTopBar onBack={back} step={step} total={SIGN_UP_STEPS.length} />
      <AuthVisual compact />
      <AuthPanel>
        <Animated.View key={step} entering={(forward ? FadeInRight : FadeInLeft).duration(240)}>
          <AuthTitle title={current.title} subtitle={current.subtitle} />
          <Shake trigger={shake}>
            <View style={styles.fields}>
              <InlineMessage message={formError} warn />
              <Controller
                key={current.field}
                name={current.field}
                control={form.control}
                render={({ field, fieldState }) => (
                  <TextField
                    label={FIELD_TEXT[current.field].label}
                    placeholder={FIELD_TEXT[current.field].placeholder}
                    value={field.value}
                    onChangeText={(v) => {
                      field.onChange(v);
                      if (current.field === "email") {
                        onEmailChange(v);
                        setEmailTaken(false);
                      }
                    }}
                    onBlur={field.onBlur}
                    error={fieldState.error?.message}
                    autoFocus
                    returnKeyType={step === LAST ? "go" : "next"}
                    submitBehavior="submit"
                    onSubmitEditing={() => void next()}
                    {...(current.field === "name"
                      ? { autoComplete: "name", textContentType: "name", autoCapitalize: "words" }
                      : current.field === "email"
                        ? { keyboardType: "email-address", autoCapitalize: "none", autoComplete: "email", textContentType: "username" }
                        : { secure: true, autoComplete: "new-password", textContentType: "newPassword" })}
                  />
                )}
              />
              {current.field === "password" ? <PasswordChecklist password={password ?? ""} email={typedEmail ?? ""} /> : null}
            </View>
          </Shake>
        </Animated.View>
      </AuthPanel>
    </PinnedActions>
  );
}

const styles = StyleSheet.create({
  fields: { gap: space.m },
});
