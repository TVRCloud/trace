import type { Category } from "@trace/shared/categories";
import { Link } from "@tanstack/react-router";
import { Plus } from "lucide-react";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { CATEGORY_GRID, CATEGORY_TILE, CategoryRadioTile } from "@/components/pickers/category-radio-tile";
import { Skeleton } from "@/components/ui/skeleton";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { cn } from "@/lib/utils";

type QueryStatus = { isPending: boolean; isError: boolean; error: unknown; isRefetching?: boolean; refetch: () => unknown };

/**
 * Category tiles (old CategoryGrid): round tokens, the chosen one ringed. Ends with a door to add your own.
 * While the categories load: tile-shaped skeletons; if they failed: Retry in place; none at all: a way to add one.
 */
export function CategoryGrid({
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
  /** The categories query, for its loading and error states. */
  status?: QueryStatus;
}) {
  const loading = !!status?.isPending;
  const showSkeleton = useDelayedLoading(loading);
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Category</legend>
      {loading ? (
        <Reserved visible={showSkeleton}>
          <div aria-busy="true" className={CATEGORY_GRID}>
            <span className="sr-only" role="status">
              Loading categories
            </span>
            {Array.from({ length: 8 }, (_, i) => (
              <div key={i} className="flex flex-col items-center gap-1.5 p-1.5" aria-hidden="true">
                <Skeleton className="size-12 rounded-full" />
                <Skeleton className="h-3 w-[70%]" />
              </div>
            ))}
          </div>
        </Reserved>
      ) : status?.isError && categories.length === 0 ? (
        <CardError error={status.error} what="load your categories" onRetry={() => void status.refetch()} retrying={status.isRefetching} />
      ) : (
        <>
          {categories.length === 0 ? <p className="mb-2 text-body-sm text-ink2">No categories yet. Add one to sort your spending.</p> : null}
          <div role="radiogroup" aria-label="Category" aria-invalid={!!error} aria-describedby={error ? "tx-category-error" : undefined} className={CATEGORY_GRID}>
            {categories.map((c, i) => (
              // The first tile takes focus when the category is missing (useFocusFirstError looks for aria-invalid).
              <CategoryRadioTile key={c.id} category={c} on={c.id === value} invalid={!!error && i === 0} onSelect={() => onChange(c.id)} tokenClassName="size-12" />
            ))}
            <Link to="/categories" className={cn(CATEGORY_TILE, "text-ink2")}>
              <span className="grid size-12 place-items-center rounded-full bg-card2" aria-hidden="true">
                <Plus className="size-5" />
              </span>
              {categories.length === 0 ? "Add one" : "Custom"}
            </Link>
          </div>
        </>
      )}
      {error ? (
        <p id="tx-category-error" role="alert" className="mt-1.5 text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </fieldset>
  );
}
