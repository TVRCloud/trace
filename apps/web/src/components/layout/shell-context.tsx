import { createContext, useContext } from "react";

// What the signed-in shell needs from features, passed in by the `_app` route
// (shared components can't import features: docs/guidelines/structure.md).
export type ShellContextValue = {
  /** `role` comes from the database (ADR 0020); it only decides what to show. The API checks it again. */
  user: { name: string; email: string; role?: string };
  signOut: () => void;
  signingOut: boolean;
  openNewEntry: () => void;
  reviewCount: number;
};

export const ShellContext = createContext<ShellContextValue | null>(null);

export function useShell(): ShellContextValue {
  const value = useContext(ShellContext);
  if (!value) throw new Error("useShell must be used inside <AppShell>");
  return value;
}
