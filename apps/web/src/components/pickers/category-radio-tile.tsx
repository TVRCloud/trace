import type { Category } from "@trace/shared/categories";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

/** The shared tile frame (also the "Custom" door at the end of the grid). */
export const CATEGORY_TILE = "flex min-w-0 flex-col items-center gap-1.5 rounded-md p-1.5 text-caption outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/** Columns for a category grid: at least 7rem a tile, so a name like "Entertainment" fits on a line. */
export const CATEGORY_GRID = "grid grid-cols-[repeat(auto-fill,minmax(7rem,1fr))] gap-2";

/**
 * One category in a radio grid: its round token and its name. The name wraps only at word boundaries (two lines at
 * most) and a word that is still too long ends in an ellipsis, never a break mid-word; `title` and the text itself carry the full name.
 */
export function CategoryRadioTile({ category, on, invalid, onSelect, tokenClassName }: { category: Category; on: boolean; invalid?: boolean; onSelect: () => void; tokenClassName?: string }) {
  return (
    <button type="button" role="radio" aria-checked={on} aria-invalid={invalid || undefined} title={category.name} onClick={onSelect} className={CATEGORY_TILE}>
      <CategoryToken category={category} className={cn("transition-transform", tokenClassName, on && "scale-105 ring-2 ring-ink ring-offset-2 ring-offset-popover")} />
      <span className={cn("-mx-1 w-[calc(100%+0.5rem)] min-w-0 text-center leading-tight [overflow-wrap:normal] [word-break:normal]", category.name.includes(" ") ? "line-clamp-2" : "block truncate", on ? "font-semibold text-ink" : "text-ink2")}>
        {category.name}
      </span>
    </button>
  );
}
