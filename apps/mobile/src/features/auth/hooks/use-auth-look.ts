import type { AppConfig } from "@trace/shared";
import { createContext, useContext } from "react";

export type AuthLook = AppConfig["auth_look"];

/** The sign-in look chosen by the auth_look app control (ADR 0020), fixed while the auth screen is open. */
export const AuthLookContext = createContext<AuthLook>("dark");

export function useAuthLook(): AuthLook {
  return useContext(AuthLookContext);
}
