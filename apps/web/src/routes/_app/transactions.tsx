import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { TransactionsPage } from "@/features/transactions/components/transactions-page";

export const Route = createFileRoute("/_app/transactions")({
  head: () => ({ meta: [{ title: "Transactions · Trace" }] }),
  // ?accountId= opens the list filtered to one account (from Overview and account pages); ?open= is the transaction shown beside the list.
  validateSearch: z.object({ accountId: z.string().optional(), open: z.string().optional() }),
  component: TransactionsRoute,
});

function TransactionsRoute() {
  const { accountId, open } = Route.useSearch();
  return <TransactionsPage key={accountId ?? "all"} accountId={accountId} openId={open} />;
}
