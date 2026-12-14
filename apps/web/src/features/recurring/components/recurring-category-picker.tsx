import { TextLink } from "@/components/ui/text-link";
import type { Category } from "@trace/shared/categories";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { CATEGORY_GRID, CategoryRadioTile } from "@/components/pickers/category-radio-tile";
import { Skeleton } from "@/components/ui/skeleton";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";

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
        <div aria-busy="true" className={CATEGORY_GRID}>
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
        <TextLink to="/categories">Add one</TextLink>
      </p>
    );
  } else {
    body = (
      <div role="radiogroup" aria-label="Category" aria-invalid={!!error} aria-describedby={error ? "rc-category-error" : undefined} className={CATEGORY_GRID}>
        {categories.map((c, i) => (
          // The first tile takes focus when the category is missing (useFocusFirstError).
          <CategoryRadioTile key={c.id} category={c} on={c.id === value} invalid={!!error && i === 0} onSelect={() => onChange(c.id)} tokenClassName="size-11" />
        ))}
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
