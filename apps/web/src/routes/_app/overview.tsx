import { createFileRoute } from "@tanstack/react-router";
import { OverviewPage } from "@/features/overview/components/overview-page";
import { accountsQuery } from "@/lib/accounts";
import { overviewQuery } from "@/lib/overview";
import { trendsQuery } from "@/lib/trends";
import { transactionsQuery } from "@/lib/transactions";

export const Route = createFileRoute("/_app/overview")({
  head: () => ({ meta: [{ title: "Home · Trace" }] }),
  // The requests that need nothing from each other start with the navigation (in parallel); the page shows skeletons until they land.
  loader: ({ context }) => {
    void context.queryClient.prefetchQuery(overviewQuery);
    void context.queryClient.prefetchQuery(accountsQuery);
    void context.queryClient.prefetchQuery(trendsQuery(6));
    void context.queryClient.prefetchInfiniteQuery(transactionsQuery({}, 12));
  },
  component: Home,
});

function Home() {
  // Whose "Hide these steps" to remember on this device.
  const { session } = Route.useRouteContext();
  return <OverviewPage userId={session?.user.id ?? ""} />;
}
