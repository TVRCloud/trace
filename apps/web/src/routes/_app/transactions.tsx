import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { TransactionsPage } from "@/features/transactions/components/transactions-page";

export const Route = createFileRoute("/_app/transactions")({
  head: () => ({ meta: [{ title: "Transactions · Trace" }] }),
  // ?accountId= opens the list filtered to one account (from Overview and account pages).
  validateSearch: z.object({ accountId: z.string().optional() }),
  component: TransactionsRoute,
});

function TransactionsRoute() {
  const { accountId } = Route.useSearch();
  return <TransactionsPage key={accountId ?? "all"} accountId={accountId} />;
}
