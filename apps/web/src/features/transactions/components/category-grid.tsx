import type { Category } from "@trace/shared/categories";
import { Link } from "@tanstack/react-router";
import { Plus } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { Skeleton } from "@/components/ui/skeleton";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { cn } from "@/lib/utils";

type QueryStatus = { isPending: boolean; isError: boolean; error: unknown; isRefetching?: boolean; refetch: () => unknown };

const TILE = "flex flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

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
          <div aria-busy="true" className="grid grid-cols-[repeat(auto-fill,minmax(5.5rem,1fr))] gap-2">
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
          <div role="radiogroup" aria-label="Category" aria-invalid={!!error} aria-describedby={error ? "tx-category-error" : undefined} className="grid grid-cols-[repeat(auto-fill,minmax(5.5rem,1fr))] gap-2">
            {categories.map((c, i) => {
              const on = c.id === value;
              return (
                <button
                  key={c.id}
                  type="button"
                  role="radio"
                  aria-checked={on}
                  // The first tile takes focus when the category is missing (useFocusFirstError looks for aria-invalid).
                  aria-invalid={error && i === 0 ? true : undefined}
                  onClick={() => onChange(c.id)}
                  className={TILE}
                >
                  <CategoryToken category={c} className={cn("size-12 transition-transform", on && "scale-105 ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
                  <span className={cn("line-clamp-2 w-full break-words text-center leading-tight", on ? "font-semibold text-ink" : "text-ink2")}>{c.name}</span>
                </button>
              );
            })}
            <Link to="/categories" className={cn(TILE, "text-ink2")}>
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
