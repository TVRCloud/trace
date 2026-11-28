import { ReceiptText } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PageHeader } from "@/components/layout/page-header";

/** Transactions (placeholder until the feature arrives). */
export function TransactionsPage() {
  return (
    <>
      <PageHeader title="Transactions" />
      <EmptyState icon={ReceiptText} title="No transactions yet" body="Payments captured from your bank messages, and the ones you add, appear here by day." />
    </>
  );
}
