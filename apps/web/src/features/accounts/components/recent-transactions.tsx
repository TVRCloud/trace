import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { TextLink } from "@/components/ui/text-link";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { categoriesQuery } from "@/lib/categories";
import { transactionsQuery } from "@/lib/transactions";

/** An account's latest transactions (old web detail page: 10, with "View all"), money moved in included. */
export function RecentTransactions({ accountId }: { accountId: string }) {
  const { mask } = useHideBalance();
  const list = useInfiniteQuery(transactionsQuery({ accountId }, 10));
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const items = list.data?.pages[0]?.items ?? [];
  const today = useToday();
  const showSkeleton = useDelayedLoading(list.isPending);
  return (
    <Card>
      <CardHeader title="Recent transactions" action={items.length ? <TextLink to="/transactions" search={{ accountId }}>See all</TextLink> : undefined} />
      {list.isPending ? (
        <Reserved visible={showSkeleton}>
          <SkeletonRows count={4} label="Loading recent transactions" className="-mx-3" />
        </Reserved>
      ) : list.isError && !list.data ? (
        <CardError error={list.error} what="load the recent transactions" onRetry={() => void list.refetch()} retrying={list.isFetching} />
      ) : items.length === 0 ? (
        <p className="text-body-sm text-ink2">No transactions yet.</p>
      ) : (
        <ul className="divide-y divide-line2">
          {items.map((t) => {
            const incoming = t.type === "income" || (t.type === "transfer" && t.toAccountId === accountId);
            const category = categories.get(t.categoryId ?? "");
            return (
              <li key={t.id} className="flex items-center gap-3 py-2.5">
                <CategoryToken category={category} transfer={t.type === "transfer"} className="size-9" />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-body-sm">{t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"))}</span>
                  <span className="block text-caption text-ink2">{dayLabel(t.localDate, today)}</span>
                </span>
                <span className={`tabular text-subhead ${incoming ? "text-income" : "text-ink"}`}>{mask(`${incoming ? "+" : "−"}${formatMoney(t.amount)}`)}</span>
              </li>
            );
          })}
        </ul>
      )}
    </Card>
  );
}
