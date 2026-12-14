import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { dayLabel } from "@trace/shared/transactions";
import type { ReactNode } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";

/** Home's latest transactions card: the five newest, each opening its detail on Transactions. `children` replaces the list while it loads or when it failed. */
export function LatestTransactions({ overview, categories, accounts, children }: { overview?: Overview; categories: Map<string, Category>; accounts: Map<string, Account>; children?: ReactNode }) {
  const { mask } = useHideBalance();
  return (
    <section aria-labelledby="home-latest" className="rounded-lg bg-card p-5 ring-1 ring-line2">
      <div className="flex items-center justify-between gap-3">
        <h2 id="home-latest" className="text-headline">
          Latest transactions
        </h2>
        <Link to="/transactions" className="rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          See all
        </Link>
      </div>
      {children ??
        (overview?.recent.length ? (
          <ul className="mt-2 divide-y divide-line2">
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
          <p className="mt-2 text-body-sm text-ink2">No transactions yet. Your latest payments show here.</p>
        ))}
    </section>
  );
}
