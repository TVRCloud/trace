import { createFileRoute } from "@tanstack/react-router";
import { TransactionsPage } from "@/features/transactions/components/transactions-page";
import { optionalText } from "@/utils/search-params";

export const Route = createFileRoute("/_app/transactions")({
  head: () => ({ meta: [{ title: "Transactions · Trace" }] }),
  // ?accountId= opens the list filtered to one account (from Overview and account pages); ?q= and ?categoryId= start it with a search or a category (from the command palette); ?open= is the transaction shown beside the list.
  validateSearch: (search: Record<string, unknown>): { accountId?: string; q?: string; categoryId?: string; open?: string } => ({
    accountId: optionalText(search.accountId),
    q: optionalText(search.q),
    categoryId: optionalText(search.categoryId),
    open: optionalText(search.open),
  }),
  component: TransactionsRoute,
});

function TransactionsRoute() {
  const { accountId, q, categoryId, open } = Route.useSearch();
  // The filters start from the URL; a new link (another account, search or category) starts the page afresh.
  return <TransactionsPage key={`${accountId ?? "all"}|${q ?? ""}|${categoryId ?? ""}`} accountId={accountId} initialSearch={q} initialCategoryId={categoryId} openId={open} />;
}
