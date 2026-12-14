import type { TransactionType } from "@trace/shared/transactions";
import { Segmented } from "@/components/ui/segmented";

const KINDS: { value: TransactionType; label: string }[] = [
  { value: "expense", label: "Spent" },
  { value: "income", label: "Received" },
  { value: "transfer", label: "Moved" },
];

/** Spent / Received / Moved: the type of a payment or of a repeating one (the New entry form and the Bills form share it). */
export function KindSwitch({ value, onChange }: { value: TransactionType; onChange: (type: TransactionType) => void }) {
  return <Segmented label="Type" value={value} options={KINDS} onChange={onChange} fill />;
}
