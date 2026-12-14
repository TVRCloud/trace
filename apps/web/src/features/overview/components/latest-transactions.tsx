import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { dayLabel } from "@trace/shared/transactions";
import type { ReactNode } from "react";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { CategoryToken } from "@/components/brand/category-token";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

/** Home's latest transactions card: the five newest, each opening its detail on Transactions. `children` replaces the list while it loads or when it failed. */
export function LatestTransactions({ overview, categories, accounts, children }: { overview?: Overview; categories: Map<string, Category>; accounts: Map<string, Account>; children?: ReactNode }) {
  const { mask } = useHideBalance();
  return (
    <Card aria-labelledby="home-latest">
      <CardHeader id="home-latest" title="Latest transactions" action={<TextLink to="/transactions">See all</TextLink>} />
      {children ??
        (overview?.recent.length ? (
          <ul className="divide-y divide-line2">
            {overview.recent.slice(0, 5).map((t) => {
              const category = categories.get(t.categoryId ?? "");
              const title = t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
              const meta = [t.type === "transfer" ? "Transfer" : category?.name, accounts.get(t.accountId)?.name].filter(Boolean).join(" · ");
              const sign = t.type === "expense" ? "−" : t.type === "income" ? "+" : "";
              return (
                <li key={t.id}>
                  <Link
                    to="/transactions"
                    search={{ open: t.id }}
                    className="-mx-3 grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-3.5 rounded-md px-3 py-3 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
                  >
                    <CategoryToken category={category} transfer={t.type === "transfer"} className="size-9" />
                    <span className="min-w-0">
                      <span className="block truncate text-subhead">{title}</span>
                      <span className="block truncate text-footnote text-ink2">{meta}</span>
                    </span>
                    <span className="flex flex-col-reverse items-end sm:flex-row sm:items-baseline sm:gap-3.5">
                      <span className="text-footnote text-ink2">{dayLabel(t.localDate, overview.today)}</span>
                      <span className={cn("tabular text-subhead", t.type === "income" ? "text-income" : "text-ink")}>
                        {mask(`${sign}${formatMoney(t.amount)}`)}
                      </span>
                    </span>
                  </Link>
                </li>
              );
            })}
          </ul>
        ) : (
          <p className="text-body-sm text-ink2">No transactions yet. Your latest payments show here.</p>
        ))}
    </Card>
  );
}
