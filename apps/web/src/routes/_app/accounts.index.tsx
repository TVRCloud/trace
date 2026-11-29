import { createFileRoute } from "@tanstack/react-router";
import { accountsQuery } from "@/lib/accounts";
import { AccountsPage } from "@/features/accounts/components/accounts-page";

export const Route = createFileRoute("/_app/accounts/")({
  head: () => ({ meta: [{ title: "Accounts · Trace" }] }),
  // Start the request with the navigation; the page shows a skeleton until it lands.
  loader: ({ context }) => void context.queryClient.prefetchQuery(accountsQuery),
  component: AccountsPage,
});
