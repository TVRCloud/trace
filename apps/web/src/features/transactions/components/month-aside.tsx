import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { Card } from "@/components/layout/card";
import { Skeleton } from "@/components/ui/skeleton";
import { categoriesQuery } from "@/lib/categories";
import { overviewQuery } from "@/lib/overview";
import { rankCategories } from "../utils/month-aside";
import { CategoryRanking } from "./category-ranking";
import { MonthFigures } from "./month-figures";

/** The aside's own frame while loading, the same height as the loaded card so nothing shifts. */
function AsideSkeleton() {
  return (
    <div aria-hidden="true" className="flex flex-col gap-5">
      <div className="grid grid-cols-2 gap-x-4 gap-y-3">
        {[0, 1, 2].map((i) => (
          <div key={i} className={i === 2 ? "col-span-full border-t border-line2 pt-3" : undefined}>
            <Skeleton className="mb-1.5 h-3 w-16" />
            <Skeleton className="h-6 w-24" />
          </div>
        ))}
      </div>
      <div className="flex flex-col gap-3.5">
        {[0, 1, 2, 3, 4, 5].map((i) => (
          <div key={i}>
            <div className="mb-2 flex justify-between">
              <Skeleton className="h-3.5 w-24" />
              <Skeleton className="h-3.5 w-12" />
            </div>
            <Skeleton className="h-1.5 w-full" />
          </div>
        ))}
      </div>
    </div>
  );
}

/**
 * The month beside the ledger on a wide window (from 80rem, sticky): spent, came in and the difference, then "Where it
 * went" by category. It reads the overview and the categories the page already has, so it asks for nothing new.
 */
export function MonthAside({ categoryId, onPickCategory }: { categoryId: string; onPickCategory: (id: string) => void }) {
  const overview = useQuery(overviewQuery);
  const categories = useQuery(categoriesQuery);
  const failed = overview.isError ? overview : categories.isError ? categories : null;
  const month = overview.data;
  const ranked = month && categories.data ? rankCategories(month.byCategory, new Map(categories.data.map((c) => [c.id, c]))) : null;
  return (
    <aside aria-label="This month" className="hidden xl:sticky xl:top-4 xl:block xl:self-start">
      <Card className="gap-5" aria-busy={!failed && !ranked ? true : undefined}>
        {failed ? (
          <CardError error={failed.error} what="load this month" onRetry={() => void failed.refetch()} retrying={failed.isFetching} />
        ) : !month || !ranked ? (
          <AsideSkeleton />
        ) : (
          <>
            <MonthFigures month={month.month} />
            <section aria-labelledby="where-it-went" className="flex flex-col gap-2">
              <h2 id="where-it-went" className="text-footnote font-semibold text-ink2">
                Where it went
              </h2>
              {ranked.top.length === 0 ? (
                <p className="text-callout text-ink2">Nothing spent yet this month.</p>
              ) : (
                <CategoryRanking top={ranked.top} more={ranked.more} moreSpent={ranked.moreSpent} selectedId={categoryId} onPick={onPickCategory} />
              )}
            </section>
          </>
        )}
      </Card>
    </aside>
  );
}
