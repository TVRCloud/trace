import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import { dueState } from "@trace/shared/recurring";
import { CategoryToken } from "@/components/brand/category-token";
import { CardError } from "@/components/feedback/card-error";
import { Button } from "@/components/ui/button";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { categoriesQuery } from "@/lib/categories";
import { recurringQuery } from "@/lib/recurring";
import { dueDayText, dueThisWeek } from "@/lib/recurring-view";

/**
 * Bills and repeats due today or in the next 7 days, with Add and Skip on the
 * ones that are due. Hidden when there are none (and while loading); when the
 * list didn't load, a small error with Retry instead of a false "nothing due".
 */
export function DueThisWeekCard({ today }: { today: string }) {
  const query = useQuery(recurringQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const { post, skip } = useRecurringActions();
  if (query.isError && !query.data) {
    return <CardError error={query.error} what="load the bills due this week" onRetry={() => void query.refetch()} retrying={query.isFetching} />;
  }
  const items = dueThisWeek(query.data ?? [], today);
  if (!items.length) return null;
  const busy = post.isPending || skip.isPending;
  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="home-due">
      <div className="flex items-baseline justify-between">
        <h2 id="home-due" className="text-headline">
          Due this week
        </h2>
        <Link to="/recurring" className="text-subhead text-link hover:underline">
          See all
        </Link>
      </div>
      <ul className="mt-2 divide-y divide-line2">
        {items.map((s) => {
          const category = categories.get(s.categoryId ?? "");
          const due = dueState(s, today) === "due";
          return (
            <li key={s.id} className="flex flex-wrap items-center gap-x-3 gap-y-2 py-2.5">
              <CategoryToken category={category} transfer={s.type === "transfer"} className="size-9" />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-body-sm">{s.payee || (s.type === "transfer" ? "Transfer" : (category?.name ?? "Other"))}</span>
                <span className="block text-caption text-ink2">{s.nextDue ? dueDayText(s.nextDue, today) : ""}</span>
              </span>
              <span className={`tabular text-subhead ${s.type === "income" ? "text-income" : "text-ink"}`}>
                {s.type === "expense" ? "−" : s.type === "income" ? "+" : ""}
                {formatMoney(s.amount)}
              </span>
              {due ? (
                <span className="flex gap-2">
                  <Button variant="ghost" size="sm" disabled={busy} onClick={() => skip.mutate(s)}>
                    Skip
                  </Button>
                  <Button size="sm" disabled={busy} onClick={() => post.mutate(s)}>
                    Add
                  </Button>
                </span>
              ) : null}
            </li>
          );
        })}
      </ul>
    </section>
  );
}
