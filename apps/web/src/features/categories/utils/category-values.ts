import type { AccountColor } from "@trace/shared/accounts";
import type { Category, CategoryIcon, CategoryKind } from "@trace/shared/categories";
import type { Bucket } from "@trace/shared/money-plan-schemas";

/** What the category form edits. `bucket` is need, want, savings or null ("not sorted"); spending categories only. */
export type CategoryValues = { name: string; icon: CategoryIcon; color: AccountColor; bucket: Bucket | null };

/** The form's starting values: the category's, or a new one's defaults (not sorted until chosen). */
export function categoryValuesFrom(category: Category | null): CategoryValues {
  return { name: category?.name ?? "", icon: category?.icon ?? "tag", color: category?.color ?? "blue", bucket: category?.bucket ?? null };
}

/** What a save sends: income categories have no bucket (the API refuses one), so it's left out for them. */
export function categoryInput(values: CategoryValues, kind: CategoryKind): CategoryValues | Omit<CategoryValues, "bucket"> {
  if (kind === "expense") return values;
  const { bucket: _bucket, ...rest } = values;
  return rest;
}
