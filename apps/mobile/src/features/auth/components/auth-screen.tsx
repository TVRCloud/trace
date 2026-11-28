import { useState } from "react";
import type { AuthMode } from "./auth-header";
import { SignInForm } from "./sign-in-form";
import { SignUpForm } from "./sign-up-form";

/**
 * Sign in and create account on one screen with a switch (the email carries
 * across). Based on the original app's Connect screen.
 */
export function AuthScreen({ initialMode }: { initialMode: AuthMode }) {
  const [mode, setMode] = useState<AuthMode>(initialMode);
  const [email, setEmail] = useState("");
  return mode === "sign-in" ? (
    <SignInForm key="sign-in" email={email} onEmailChange={setEmail} onModeChange={setMode} />
  ) : (
    <SignUpForm key="sign-up" email={email} onEmailChange={setEmail} onModeChange={setMode} />
  );
}
