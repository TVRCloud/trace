import { useState } from "react";
import { SignInForm } from "./sign-in-form";
import { SignUpForm } from "./sign-up-form";

export type AuthMode = "sign-in" | "sign-up";

/**
 * Sign in and create account behind one route each, switching in place so the
 * email carries across.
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
