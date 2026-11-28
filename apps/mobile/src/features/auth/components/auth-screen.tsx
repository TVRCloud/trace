import { StatusBar } from "expo-status-bar";
import { useState } from "react";
import { useAppConfig } from "@/hooks/use-app-config";
import { SchemeContext } from "@/theme/scheme-context";
import { AuthLookContext } from "../hooks/use-auth-look";
import { SignInForm } from "./sign-in-form";
import { SignUpForm } from "./sign-up-form";

export type AuthMode = "sign-in" | "sign-up";

/**
 * Sign in and create account behind one route each, switching in place so the
 * email carries across. The look comes from the auth_look app control
 * (ADR 0020): "dark" is always dark whatever the system setting; "sheet"
 * follows it.
 */
export function AuthScreen({ initialMode }: { initialMode: AuthMode }) {
  const [mode, setMode] = useState<AuthMode>(initialMode);
  const [email, setEmail] = useState("");
  // Fixed for as long as the screen is open: a new value from the admin
  // applies the next time it opens, never mid-screen.
  const [look] = useState(useAppConfig().auth_look);
  return (
    <AuthLookContext.Provider value={look}>
    <SchemeContext.Provider value={look === "dark" ? "dark" : null}>
      {look === "dark" ? <StatusBar style="light" /> : null}
      {mode === "sign-in" ? (
        <SignInForm key="sign-in" email={email} onEmailChange={setEmail} onModeChange={setMode} />
      ) : (
        <SignUpForm key="sign-up" email={email} onEmailChange={setEmail} onModeChange={setMode} />
      )}
    </SchemeContext.Provider>
    </AuthLookContext.Provider>
  );
}
