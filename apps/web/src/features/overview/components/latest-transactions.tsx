import { Link } from "@tanstack/react-router";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { dayLabel } from "@trace/shared/transactions";
import type { ReactNode } from "react";
import { CategoryToken } from "@/components/brand/category-token";

/** Overview's latest transactions card. `children` replaces the list while it loads or when it failed. */
export function LatestTransactions({ overview, categories, children }: { overview?: Overview; categories: Map<string, Category>; children?: ReactNode }) {
  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2">
      <div className="flex items-baseline justify-between">
        <h2 className="text-headline">Latest transactions</h2>
        <Link to="/transactions" className="text-subhead text-link hover:underline">
          See all
        </Link>
      </div>
      {children ??
        (overview?.recent.length ? (
          <ul className="mt-2 divide-y divide-line2">
            {overview.recent.slice(0, 5).map((t) => {
              const category = categories.get(t.categoryId ?? "");
              return (
                <li key={t.id} className="flex items-center gap-3 py-2.5">
                  <CategoryToken category={category} transfer={t.type === "transfer"} className="size-9" />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-body-sm">{t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"))}</span>
                    <span className="block text-caption text-ink2">{dayLabel(t.localDate, overview.today)}</span>
                  </span>
                  <span className={`tabular text-subhead ${t.type === "income" ? "text-income" : "text-ink"}`}>
                    {t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}
                    {formatMoney(t.amount)}
                  </span>
                </li>
              );
            })}
          </ul>
        ) : (
          <p className="mt-2 text-body-sm text-ink2">No transactions yet.</p>
        ))}
    </section>
  );
}
