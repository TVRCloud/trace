import { Wallet } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PageHeader } from "@/components/layout/page-header";

/** Accounts (placeholder until the feature arrives). */
export function AccountsPage() {
  return (
    <>
      <PageHeader title="Accounts" />
      <EmptyState icon={Wallet} title="No accounts yet" body="Your bank accounts, cards, cash and wallets, with balances worked out from what you spend." />
    </>
  );
}
