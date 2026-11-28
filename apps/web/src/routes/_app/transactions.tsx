import { createFileRoute } from "@tanstack/react-router";
import { TransactionsPage } from "@/features/transactions/components/transactions-page";

export const Route = createFileRoute("/_app/transactions")({
  head: () => ({ meta: [{ title: "Transactions · Trace" }] }),
  component: TransactionsPage,
});
