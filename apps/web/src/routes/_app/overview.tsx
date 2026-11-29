import { createFileRoute } from "@tanstack/react-router";
import { overviewQuery } from "@/features/overview/api/overview-api";
import { OverviewPage } from "@/features/overview/components/overview-page";
import { accountsQuery } from "@/lib/accounts";

export const Route = createFileRoute("/_app/overview")({
  head: () => ({ meta: [{ title: "Overview · Trace" }] }),
  // Both requests start with the navigation; the page shows skeletons until they land.
  loader: ({ context }) => {
    void context.queryClient.prefetchQuery(overviewQuery);
    void context.queryClient.prefetchQuery(accountsQuery);
  },
  component: OverviewPage,
});
