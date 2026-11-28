import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { CategoryToken } from "@/components/brand/category-token";

/** This month's spending by category (old SpendingCard): a stacked bar of category colours, the top 4, then everything else. */
export function SpendingCard({ overview, categories }: { overview: Overview; categories: Map<string, Category> }) {
  const total = overview.month.spent;
  const top = overview.byCategory.slice(0, 4);
  const rest = overview.byCategory.slice(4).reduce((s, c) => s + c.spent, 0);
  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2">
      <h2 className="text-headline">Spending</h2>
      <p className="text-caption text-ink2">Spent this month</p>
      <p className="tabular font-display text-title1">{formatMoney(total, { whole: true })}</p>
      {total ? (
        <>
          <div className="mt-3 flex h-2.5 gap-0.5 overflow-hidden rounded-full" aria-hidden="true">
            {overview.byCategory.map((c) => (
              <span key={c.categoryId} style={{ flexGrow: c.spent, backgroundColor: `var(--t-row-${categories.get(c.categoryId)?.color ?? "graphite"})` }} />
            ))}
          </div>
          <ul className="mt-3 divide-y divide-line2">
            {top.map((c) => {
              const category = categories.get(c.categoryId);
              return (
                <li key={c.categoryId} className="flex items-center gap-3 py-2">
                  <CategoryToken category={category} className="size-8" />
                  <span className="min-w-0 flex-1 truncate text-body-sm">{category?.name ?? "Other"}</span>
                  <span className="tabular text-body-sm">{formatMoney(c.spent, { whole: true })}</span>
                  <span className="tabular w-10 text-right text-caption text-ink2">{Math.round((c.spent / total) * 100)}%</span>
                </li>
              );
            })}
            {rest ? (
              <li className="flex items-center gap-3 py-2 text-ink2">
                <span className="size-8" aria-hidden="true" />
                <span className="flex-1 text-body-sm">Everything else</span>
                <span className="tabular text-body-sm">{formatMoney(rest, { whole: true })}</span>
                <span className="tabular w-10 text-right text-caption">{Math.round((rest / total) * 100)}%</span>
              </li>
            ) : null}
          </ul>
        </>
      ) : (
        <p className="mt-2 text-body-sm text-ink2">Nothing spent this month yet.</p>
      )}
    </section>
  );
}
