import { createFileRoute } from "@tanstack/react-router";
import { accountsQuery } from "@/features/accounts/api/accounts-api";
import { AccountDetailPage } from "@/features/accounts/components/account-detail-page";

export const Route = createFileRoute("/_app/accounts/$accountId")({
  head: () => ({ meta: [{ title: "Account · Trace" }] }),
  loader: ({ context }) => void context.queryClient.prefetchQuery(accountsQuery),
  component: AccountDetailRoute,
});

function AccountDetailRoute() {
  const { accountId } = Route.useParams();
  return <AccountDetailPage accountId={accountId} />;
}
