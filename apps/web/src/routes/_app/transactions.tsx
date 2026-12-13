import { createFileRoute } from "@tanstack/react-router";
import { TransactionsPage } from "@/features/transactions/components/transactions-page";
import { optionalText } from "@/utils/search-params";

export const Route = createFileRoute("/_app/transactions")({
  head: () => ({ meta: [{ title: "Transactions · Trace" }] }),
  // ?accountId= opens the list filtered to one account (from Overview and account pages); ?open= is the transaction shown beside the list.
  validateSearch: (search: Record<string, unknown>): { accountId?: string; open?: string } => ({ accountId: optionalText(search.accountId), open: optionalText(search.open) }),
  component: TransactionsRoute,
});

function TransactionsRoute() {
  const { accountId, open } = Route.useSearch();
  return <TransactionsPage key={accountId ?? "all"} accountId={accountId} openId={open} />;
}
