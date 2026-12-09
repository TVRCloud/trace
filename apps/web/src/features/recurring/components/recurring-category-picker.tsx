import type { Category } from "@trace/shared/categories";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

/** Category tiles for a series: round tokens, the chosen one ringed. */
export function RecurringCategoryPicker({ categories, value, onChange, error }: { categories: Category[]; value: string; onChange: (id: string) => void; error?: string }) {
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Category</legend>
      <div role="radiogroup" aria-label="Category" aria-invalid={!!error} className="grid grid-cols-[repeat(auto-fill,minmax(5rem,1fr))] gap-2">
        {categories.map((c) => {
          const on = c.id === value;
          return (
            <button
              key={c.id}
              type="button"
              role="radio"
              aria-checked={on}
              onClick={() => onChange(c.id)}
              className="flex flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
            >
              <CategoryToken category={c} className={cn("size-11 transition-transform", on && "scale-105 ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
              <span className={cn("line-clamp-2 w-full break-words text-center leading-tight", on ? "font-semibold text-ink" : "text-ink2")}>{c.name}</span>
            </button>
          );
        })}
      </div>
      {error ? <p role="alert" className="mt-1.5 text-footnote text-expense">{error}</p> : null}
    </fieldset>
  );
}
