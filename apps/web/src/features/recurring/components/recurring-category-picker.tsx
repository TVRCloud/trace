import { Link } from "@tanstack/react-router";
import type { Category } from "@trace/shared/categories";
import { CategoryToken } from "@/components/brand/category-token";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { Skeleton } from "@/components/ui/skeleton";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { cn } from "@/lib/utils";

type QueryStatus = { isPending: boolean; isError: boolean; error: unknown; isRefetching?: boolean; refetch: () => unknown };

/**
 * Category tiles for a series: round tokens, the chosen one ringed.
 * Loading: tile-shaped skeletons; failed: Retry in place; none: a link to add one.
 */
export function RecurringCategoryPicker({
  categories,
  value,
  onChange,
  error,
  status,
}: {
  categories: Category[];
  value: string;
  onChange: (id: string) => void;
  error?: string;
  status?: QueryStatus;
}) {
  const showSkeleton = useDelayedLoading(!!status?.isPending);
  let body;
  if (status?.isPending) {
    body = (
      <Reserved visible={showSkeleton}>
        <div aria-busy="true" className="grid grid-cols-[repeat(auto-fill,minmax(5rem,1fr))] gap-2">
          <span className="sr-only" role="status">
            Loading categories
          </span>
          {Array.from({ length: 8 }, (_, i) => (
            <div key={i} className="flex flex-col items-center gap-1.5 p-1.5" aria-hidden="true">
              <Skeleton className="size-11 rounded-full" />
              <Skeleton className="h-3 w-[70%]" />
            </div>
          ))}
        </div>
      </Reserved>
    );
  } else if (status?.isError && categories.length === 0) {
    body = <CardError error={status.error} what="load your categories" onRetry={() => void status.refetch()} retrying={status.isRefetching} />;
  } else if (categories.length === 0) {
    body = (
      <p className="text-body-sm text-ink2">
        No categories yet.{" "}
        <Link to="/categories" className="text-link underline-offset-4 hover:underline">
          Add one
        </Link>
      </p>
    );
  } else {
    body = (
      <div role="radiogroup" aria-label="Category" aria-invalid={!!error} aria-describedby={error ? "rc-category-error" : undefined} className="grid grid-cols-[repeat(auto-fill,minmax(5rem,1fr))] gap-2">
        {categories.map((c, i) => {
          const on = c.id === value;
          return (
            <button
              key={c.id}
              type="button"
              role="radio"
              aria-checked={on}
              // The first tile takes focus when the category is missing (useFocusFirstError).
              aria-invalid={error && i === 0 ? true : undefined}
              onClick={() => onChange(c.id)}
              className="flex flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
            >
              <CategoryToken category={c} className={cn("size-11 transition-transform", on && "scale-105 ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
              <span className={cn("line-clamp-2 w-full break-words text-center leading-tight", on ? "font-semibold text-ink" : "text-ink2")}>{c.name}</span>
            </button>
          );
        })}
      </div>
    );
  }
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Category</legend>
      {body}
      {error ? (
        <p id="rc-category-error" role="alert" className="mt-1.5 text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </fieldset>
  );
}
