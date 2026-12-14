import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { ReceiptText } from "lucide-react";
import { signedAmount } from "@trace/shared/money-display";
import { dayLabel } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { TextLink } from "@/components/ui/text-link";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { useToday } from "@/hooks/use-today";
import { categoriesQuery } from "@/lib/categories";
import { transactionsQuery } from "@/lib/transactions";
import { transactionTitle } from "@/utils/transaction-title";

/** An account's latest transactions (old web detail page: 10, with "View all"), money moved in included. */
export function RecentTransactions({ accountId }: { accountId: string }) {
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
        <EmptyState layout="inline" icon={ReceiptText} title="No transactions yet" body="Payments on this account show here." />
      ) : (
        <ul className="-mx-3">
          {items.map((t) => {
            const incoming = t.type === "income" || (t.type === "transfer" && t.toAccountId === accountId);
            const category = categories.get(t.categoryId ?? "");
            return (
              <li key={t.id}>
                <ListRow
                  leading={<CategoryToken category={category} transfer={t.type === "transfer"} className="size-10" />}
                  title={transactionTitle(t, category)}
                  subtitle={dayLabel(t.localDate, today)}
                  amount={{ text: signedAmount(incoming ? "income" : "expense", t.amount), tone: incoming ? "income" : "ink" }}
                />
              </li>
            );
          })}
        </ul>
      )}
    </Card>
  );
}
