import { TransactionForm } from "./transaction-form";

/** New entry (opened from the sidebar or the round button): the transaction form; closes after saving. */
export function NewEntryPanel({ onDone }: { onDone: () => void }) {
  return <TransactionForm onDone={onDone} />;
}
