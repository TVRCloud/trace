import type { NewEntryIntent } from "@/components/layout/shell-context";
import { TransactionForm } from "./transaction-form";

/**
 * New entry (opened from the sidebar, the round button, or a screen that knows what it is for, like an account's
 * Transfer or a card's Pay bill): the transaction form, preset by `intent`; closes after saving.
 */
export function NewEntryPanel({ onDone, intent }: { onDone: () => void; intent?: NewEntryIntent | null }) {
  return <TransactionForm onDone={onDone} preset={intent ?? undefined} />;
}
