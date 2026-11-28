import { ReceiptText } from "lucide-react-native";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { EmptyState } from "@/components/ui/empty-state";

/** Transactions tab (placeholder until transactions arrive). */
export function TransactionsScreen() {
  return (
    <LargeTitleScreen title="Transactions" showProfile>
      <EmptyState
        icon={ReceiptText}
        title="No transactions yet"
        body="Payments captured from your bank messages, and the ones you add, appear here by day."
      />
    </LargeTitleScreen>
  );
}
