import { createFileRoute } from "@tanstack/react-router";
import { accountsQuery } from "@/lib/accounts";
import { CardsPage } from "@/features/accounts/components/cards-page";

export const Route = createFileRoute("/_app/accounts/cards")({
  head: () => ({ meta: [{ title: "Credit cards · Trace" }] }),
  loader: ({ context }) => void context.queryClient.prefetchQuery(accountsQuery),
  component: CardsPage,
});
