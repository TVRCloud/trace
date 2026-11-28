import { StatusBar } from "expo-status-bar";
import { useState } from "react";
import { SchemeContext } from "@/theme/scheme-context";
import { SignInForm } from "./sign-in-form";
import { SignUpForm } from "./sign-up-form";

export type AuthMode = "sign-in" | "sign-up";

/**
 * Sign in and create account behind one route each, switching in place so the
 * email carries across. Always dark (graphite ground, ember light), whatever
 * the system setting.
 */
export function AuthScreen({ initialMode }: { initialMode: AuthMode }) {
  const [mode, setMode] = useState<AuthMode>(initialMode);
  const [email, setEmail] = useState("");
  return (
    <SchemeContext.Provider value="dark">
      <StatusBar style="light" />
      {mode === "sign-in" ? (
        <SignInForm key="sign-in" email={email} onEmailChange={setEmail} onModeChange={setMode} />
      ) : (
        <SignUpForm key="sign-up" email={email} onEmailChange={setEmail} onModeChange={setMode} />
      )}
    </SchemeContext.Provider>
  );
}
