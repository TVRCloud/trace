import type { TransactionType } from "@trace/shared/transactions";
import { createContext, useContext } from "react";

/**
 * What New entry opens with, when a screen knows: a transfer out of this account, a bill paid into this card, an amount
 * (paise), or a transaction to add again (its category and what it was for).
 */
export type NewEntryIntent = { type?: TransactionType; accountId?: string; toAccountId?: string; amount?: number; categoryId?: string; payee?: string };

// What the signed-in shell needs from features, passed in by the `_app` route
// (shared components can't import features: docs/guidelines/structure.md).
export type ShellContextValue = {
  /** `role` comes from the database (ADR 0020); it only decides what to show. The API checks it again. */
  user: { name: string; email: string; role?: string };
  signOut: () => void;
  signingOut: boolean;
  /** Opens New entry, blank or preset by `intent`. Call it as `() => openNewEntry()` from a click, never pass the event. */
  openNewEntry: (intent?: NewEntryIntent) => void;
  reviewCount: number;
  /** Whether the bell shows its unread dot. */
  hasUnread: boolean;
};

export const ShellContext = createContext<ShellContextValue | null>(null);

export function useShell(): ShellContextValue {
  const value = useContext(ShellContext);
  if (!value) throw new Error("useShell must be used inside <AppShell>");
  return value;
}
