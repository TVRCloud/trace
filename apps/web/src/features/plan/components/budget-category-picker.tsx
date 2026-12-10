import type { Category } from "@trace/shared/categories";
import { CircleAlert } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

/**
 * The category grid of a new budget. Its loading, failed and empty states are
 * its own: never an empty grid that looks like "no categories".
 */
export function BudgetCategoryPicker({
  options,
  value,
  onChange,
  error,
  status,
  onRetry,
}: {
  options: Category[];
  value: string;
  onChange: (id: string) => void;
  error?: string;
  status: "pending" | "error" | "success";
  onRetry: () => void;
}) {
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Category</legend>
      {status === "pending" ? (
        <div aria-busy="true" className="grid grid-cols-[repeat(auto-fill,minmax(4.5rem,1fr))] gap-2">
          <span className="sr-only" role="status">
            Loading categories
          </span>
          {Array.from({ length: 8 }, (_, i) => (
            <span key={i} aria-hidden="true" className="mx-auto size-11 rounded-full bg-muted motion-safe:animate-[pulse_1.5s_ease-in-out_infinite]" />
          ))}
        </div>
      ) : status === "error" ? (
        <p role="alert" className="flex flex-wrap items-center gap-2 text-body-sm text-ink2">
          Your categories didn't load.
          <button type="button" onClick={onRetry} className="text-link underline-offset-4 outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
            Retry
          </button>
        </p>
      ) : options.length === 0 ? (
        <p className="text-body-sm text-ink2">Every spending category already has a budget this month.</p>
      ) : (
        // tabIndex -1: focus lands here after a failed submit (useFocusFirstError looks for aria-invalid).
        <div
          role="radiogroup"
          aria-label="Category"
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? "budget-category-error" : undefined}
          tabIndex={-1}
          className="grid grid-cols-[repeat(auto-fill,minmax(4.5rem,1fr))] gap-2 rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
        >
          {options.map((c) => (
            <button
              key={c.id}
              type="button"
              role="radio"
              aria-checked={c.id === value}
              onClick={() => onChange(c.id)}
              className="flex flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
            >
              <CategoryToken category={c} className={cn("size-11", c.id === value && "ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
              <span className={cn("w-full truncate text-center", c.id === value ? "font-semibold" : "text-ink2")}>{c.name}</span>
            </button>
          ))}
        </div>
      )}
      {error ? (
        <p id="budget-category-error" role="alert" className="mt-2 flex items-center gap-1.5 text-footnote text-expense">
          <CircleAlert className="size-4 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
    </fieldset>
  );
}
