import { createFileRoute } from "@tanstack/react-router";
import { OverviewPage } from "@/features/overview/components/overview-page";
import { addDays, todayIn } from "@trace/shared/dates";
import { accountsQuery, netWorthQuery } from "@/lib/accounts";
import { FALLBACK_SETTINGS } from "@/lib/settings";
import { NET_WORTH_DAYS } from "@/features/overview/utils/sparkline";
import { overviewQuery } from "@/lib/overview";
import { trendsQuery } from "@/lib/trends";
import { transactionsQuery } from "@/lib/transactions";

export const Route = createFileRoute("/_app/overview")({
  head: () => ({ meta: [{ title: "Home · Trace" }] }),
  // The requests that need nothing from each other start with the navigation (in parallel); the page shows skeletons until they land.
  loader: ({ context }) => {
    void context.queryClient.prefetchQuery(overviewQuery);
    void context.queryClient.prefetchQuery(accountsQuery);
    void context.queryClient.prefetchQuery(netWorthQuery(addDays(todayIn(FALLBACK_SETTINGS.timezone), -NET_WORTH_DAYS)));
    void context.queryClient.prefetchQuery(trendsQuery(6));
    void context.queryClient.prefetchInfiniteQuery(transactionsQuery({}, 12));
  },
  component: OverviewPage,
});
