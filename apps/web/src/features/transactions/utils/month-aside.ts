import type { Category } from "@trace/shared/categories";

export type RankedCategory = { id: string; name: string; color: string; spent: number; archived: boolean };

/** How many categories "Where it went" lists before "N more". */
export const TOP_CATEGORIES = 6;

/** The month in three figures: what went out, what received, and what is left of it (negative when more went out). */
export function monthFigures(month: { spent: number; income: number }): { spent: number; income: number; difference: number } {
  return { spent: month.spent, income: month.income, difference: month.income - month.spent };
}

/**
 * The month's spending by category, biggest first: the top `limit` with their name and colour, then how many are left
 * out and what they add up to. Categories with nothing spent are dropped; one not in `categories` reads "Other".
 */
export function rankCategories(
  byCategory: readonly { categoryId: string; spent: number }[],
  categories: ReadonlyMap<string, Pick<Category, "name" | "color" | "archivedAt">>,
  limit = TOP_CATEGORIES,
): { top: RankedCategory[]; more: number; moreSpent: number } {
  const ranked = byCategory
    .filter((c) => c.spent > 0)
    .map((c) => {
      const category = categories.get(c.categoryId);
      return { id: c.categoryId, name: category?.name ?? "Other", color: category?.color ?? "graphite", spent: c.spent, archived: !category || category.archivedAt !== null };
    })
    .sort((a, b) => b.spent - a.spent);
  const rest = ranked.slice(limit);
  return { top: ranked.slice(0, limit), more: rest.length, moreSpent: rest.reduce((sum, c) => sum + c.spent, 0) };
}
