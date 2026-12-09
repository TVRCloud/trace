import { createFileRoute } from "@tanstack/react-router";
import { RecurringPage } from "@/features/recurring/components/recurring-page";
import { categoriesQuery } from "@/lib/categories";
import { recurringQuery } from "@/lib/recurring";

export const Route = createFileRoute("/_app/recurring")({
  head: () => ({ meta: [{ title: "Bills and recurring · Trace" }] }),
  loader: ({ context }) => {
    void context.queryClient.prefetchQuery(recurringQuery);
    void context.queryClient.prefetchQuery(categoriesQuery);
  },
  component: RecurringPage,
});
