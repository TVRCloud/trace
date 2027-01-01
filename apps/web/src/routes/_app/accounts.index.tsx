import { createFileRoute } from "@tanstack/react-router";
import { accountsQuery } from "@/lib/accounts";
import { AccountsPage } from "@/features/accounts/components/accounts-page";

const ADD_TYPES = ["bank", "cash", "credit_card"] as const;
type AddType = (typeof ADD_TYPES)[number];

export const Route = createFileRoute("/_app/accounts/")({
  head: () => ({ meta: [{ title: "Accounts · Trace" }] }),
  // Start the request with the navigation; the page shows a skeleton until it lands.
  loader: ({ context }) => void context.queryClient.prefetchQuery(accountsQuery),
  // ?add=bank|cash|credit_card opens the add form on that type (Home, Review and Cards link to it).
  validateSearch: (search: Record<string, unknown>): { add?: AddType } => (ADD_TYPES.includes(search.add as AddType) ? { add: search.add as AddType } : {}),
  component: AccountsRoute,
});

function AccountsRoute() {
  const { add } = Route.useSearch();
  return <AccountsPage add={add} />;
}
