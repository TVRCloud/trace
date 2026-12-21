import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import type { Overview } from "@trace/shared/overview";
import { dayLabel } from "@trace/shared/transactions";
import { ArrowDownUp } from "lucide-react";
import type { ReactNode } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { ListRow } from "@/components/layout/list-row";
import { CategoryToken } from "@/components/brand/category-token";
import { TextLink } from "@/components/ui/text-link";
import { transactionTitle } from "@/utils/transaction-title";

/** Home's latest transactions card: the five newest, each opening its detail on Transactions. `children` replaces the list while it loads or when it failed. */
export function LatestTransactions({ overview, categories, accounts, children }: { overview?: Overview; categories: Map<string, Category>; accounts: Map<string, Account>; children?: ReactNode }) {
  return (
    <Card aria-labelledby="home-latest">
      <CardHeader id="home-latest" title="Latest transactions" action={<TextLink to="/transactions">See all</TextLink>} />
      {children ??
        (overview?.recent.length ? (
          <ul className="-mx-3">
            {overview.recent.slice(0, 5).map((t) => {
              const category = categories.get(t.categoryId ?? "");
              return (
                <li key={t.id}>
                  <ListRow
                    to="/transactions"
                    search={{ open: t.id }}
                    leading={<CategoryToken category={category} transfer={t.type === "transfer"} className="size-10" />}
                    title={transactionTitle(t, category)}
                    subtitle={[t.type === "transfer" ? (t.payee ? "Moved" : undefined) : category?.name, accounts.get(t.accountId)?.name].filter(Boolean).join(" · ")}
                    meta={dayLabel(t.localDate, overview.today)}
                    amount={{ text: signedAmount(t.type, t.amount), tone: t.type === "income" ? "income" : "ink" }}
                  />
                </li>
              );
            })}
          </ul>
        ) : (
          <EmptyState layout="inline" icon={ArrowDownUp} title="No transactions yet" body="Your latest payments show here." />
        ))}
    </Card>
  );
}
