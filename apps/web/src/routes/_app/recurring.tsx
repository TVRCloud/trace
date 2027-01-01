import { createFileRoute } from "@tanstack/react-router";
import { RecurringPage } from "@/features/recurring/components/recurring-page";
import { categoriesQuery } from "@/lib/categories";
import { recurringQuery } from "@/lib/recurring";

export const Route = createFileRoute("/_app/recurring")({
  head: () => ({ meta: [{ title: "Bills · Trace" }] }),
  loader: ({ context }) => {
    void context.queryClient.prefetchQuery(recurringQuery);
    void context.queryClient.prefetchQuery(categoriesQuery);
  },
  // ?add=bill opens the new bill form (Plan links to it). Anything else is ignored.
  validateSearch: (search: Record<string, unknown>): { add?: "bill" } => (search.add === "bill" ? { add: "bill" } : {}),
  component: RecurringRoute,
});

function RecurringRoute() {
  const { add } = Route.useSearch();
  return <RecurringPage add={add} />;
}
