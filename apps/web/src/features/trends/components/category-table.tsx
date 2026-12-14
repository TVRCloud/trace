import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { CategoryToken } from "@/components/brand/category-token";
import type { TrendsCategory } from "../api/trends-api";
import { categorySpentText, changeText, usualHeading } from "../utils/trends-text";

const money = (paise: number) => formatMoney(paise, { whole: true });

/**
 * Each spending category this period against its usual (the average of the full months before it), biggest first. The
 * change is in words, never red (ADR 0036). With no earlier month to average, the usual and change columns are left out.
 */
export function CategoryTable({ rows, categories, usual, heading }: { rows: TrendsCategory[]; categories: ReadonlyMap<string, Category>; usual: number; heading: string }) {
  const { mask } = useHideBalance();
  const sorted = [...rows].sort((a, b) => b.spent - a.spent);
  return (
    <section aria-labelledby="trends-categories" className="rounded-lg bg-card p-5 ring-1 ring-line2">
      <h2 id="trends-categories" className="text-headline">
        By category
      </h2>
      <p className="mt-0.5 text-footnote text-ink2">{heading}</p>
      {sorted.length === 0 ? (
        <p className="mt-4 text-body-sm text-ink2">Nothing spent in this month yet.</p>
      ) : (
        <div className="mt-2 overflow-x-auto">
        <table className="w-full text-body-sm">
          <thead className="text-footnote text-ink2">
            <tr className="text-left">
              <th scope="col" className="py-2 pr-3 font-normal">
                Category
              </th>
              <th scope="col" className="py-2 text-right font-normal">
                This month
              </th>
              {usual > 0 ? (
                <>
                  <th scope="col" className="hidden py-2 pl-3 text-right font-normal sm:table-cell">
                    {usualHeading(usual)}
                  </th>
                  <th scope="col" className="hidden py-2 pl-3 text-right font-normal sm:table-cell">
                    Change
                  </th>
                </>
              ) : null}
            </tr>
          </thead>
          <tbody>
            {sorted.map((r) => {
              const category = categories.get(r.categoryId);
              return (
                <tr key={r.categoryId} className="border-t border-line2 align-top">
                  <th scope="row" className="py-3 pr-3 text-left font-normal">
                    <span className="flex items-center gap-3">
                      <CategoryToken category={category} className="size-8" />
                      <span className="min-w-0">
                        <span className="block truncate">{category?.name ?? "Category"}</span>
                        {usual > 0 && r.change !== null ? <span className="block text-footnote text-ink2 sm:hidden">{mask(changeText(r.change))}</span> : null}
                      </span>
                    </span>
                  </th>
                  <td className="tabular py-3 text-right">{mask(categorySpentText(r.spent))}</td>
                  {usual > 0 ? (
                    <>
                      <td className="tabular hidden py-3 pl-3 text-right text-ink2 sm:table-cell">{r.average === null ? "–" : mask(money(r.average))}</td>
                      <td className="hidden py-3 pl-3 text-right text-ink2 sm:table-cell">{r.change === null ? "" : mask(changeText(r.change))}</td>
                    </>
                  ) : null}
                </tr>
              );
            })}
          </tbody>
        </table>
        </div>
      )}
    </section>
  );
}
