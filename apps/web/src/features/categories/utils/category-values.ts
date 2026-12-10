import type { AccountColor } from "@trace/shared/accounts";
import type { Category, CategoryIcon } from "@trace/shared/categories";

/** What the category form edits. */
export type CategoryValues = { name: string; icon: CategoryIcon; color: AccountColor };

/** The form's starting values: the category's, or a new one's defaults. */
export function categoryValuesFrom(category: Category | null): CategoryValues {
  return { name: category?.name ?? "", icon: category?.icon ?? "tag", color: category?.color ?? "blue" };
}
