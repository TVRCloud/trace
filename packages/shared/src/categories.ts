import type { AccountColor } from "./accounts";
import type { Bucket } from "./money-plan-schemas";

export type { CreateCategoryInput, UpdateCategoryInput } from "./categories-schemas";

// Categories (issue #19): a real table with defaults made for every new
// person, instead of the old app's free text and three different lists.

export const CATEGORY_KINDS = ["expense", "income"] as const;
export type CategoryKind = (typeof CATEGORY_KINDS)[number];

/** Icons a category can use; each app maps the key to its Lucide icon. */
export const CATEGORY_ICONS = [
  "utensils",
  "basket",
  "bag",
  "car",
  "fuel",
  "plane",
  "film",
  "repeat",
  "receipt",
  "zap",
  "home",
  "heart",
  "school",
  "gift",
  "shirt",
  "phone",
  "paw",
  "dumbbell",
  "coffee",
  "baby",
  "briefcase",
  "arrow-down",
  "tag",
  "piggy-bank",
  "landmark",
] as const;
export type CategoryIcon = (typeof CATEGORY_ICONS)[number];

/**
 * Defaults, from the old app's category style map (names, icons, colours), with each expense category's bucket
 * (ADR 0036; Other stays not sorted). Investments and EMI are for new people; existing people get them only from
 * the plan setup (PUT /api/categories/buckets with addDefaults).
 */
export const DEFAULT_CATEGORIES: readonly { kind: CategoryKind; name: string; icon: CategoryIcon; color: AccountColor; bucket: Bucket | null }[] = [
  { kind: "expense", name: "Food", icon: "utensils", color: "amber", bucket: "want" },
  { kind: "expense", name: "Groceries", icon: "basket", color: "green", bucket: "need" },
  { kind: "expense", name: "Shopping", icon: "bag", color: "purple", bucket: "want" },
  { kind: "expense", name: "Transport", icon: "car", color: "blue", bucket: "need" },
  { kind: "expense", name: "Fuel", icon: "fuel", color: "blue", bucket: "need" },
  { kind: "expense", name: "Travel", icon: "plane", color: "teal", bucket: "want" },
  { kind: "expense", name: "Entertainment", icon: "film", color: "pink", bucket: "want" },
  { kind: "expense", name: "Subscriptions", icon: "repeat", color: "pink", bucket: "want" },
  { kind: "expense", name: "Bills", icon: "receipt", color: "yellow", bucket: "need" },
  { kind: "expense", name: "Utilities", icon: "zap", color: "yellow", bucket: "need" },
  { kind: "expense", name: "Rent", icon: "home", color: "indigo", bucket: "need" },
  { kind: "expense", name: "Health", icon: "heart", color: "red", bucket: "need" },
  { kind: "expense", name: "Education", icon: "school", color: "indigo", bucket: "need" },
  { kind: "expense", name: "EMI", icon: "landmark", color: "graphite", bucket: "need" },
  { kind: "expense", name: "Investments", icon: "piggy-bank", color: "teal", bucket: "savings" },
  { kind: "expense", name: "Other", icon: "tag", color: "graphite", bucket: null },
  { kind: "income", name: "Salary", icon: "briefcase", color: "green", bucket: null },
  { kind: "income", name: "Other income", icon: "arrow-down", color: "green", bucket: null },
];

/** The defaults the plan setup can add for people who lack them, by PLAN_DEFAULTS key. */
export const PLAN_DEFAULT_NAMES = { investments: "Investments", emi: "EMI" } as const;

/** The 400 when a bucket is sent for an income category, on `bucket`. */
export const BUCKET_INCOME_MESSAGE = "Only spending categories go in needs, wants or savings.";

export const CATEGORY_NAME_MAX = 40;
export const CATEGORIES_MAX = 200;


export type Category = {
  id: string;
  kind: CategoryKind;
  name: string;
  icon: CategoryIcon;
  color: AccountColor;
  sortOrder: number;
  archivedAt: number | null;
  /**
   * Need, want or savings (ADR 0036); null is "not sorted" (a subcategory then uses its parent's). Income categories
   * are always null. The API always sends it; optional only so code written before it still compiles.
   */
  bucket?: Bucket | null;
  /** Last change (Unix ms): send it back as `X-Base-Updated-At` to catch edits from another device (ADR 0032). */
  updatedAt?: number;
};

/** Live categories of a kind, in order, for pickers. */
export function pickable(categories: readonly Category[], kind: CategoryKind): Category[] {
  return categories.filter((c) => c.kind === kind && c.archivedAt === null).sort((a, b) => a.sortOrder - b.sortOrder);
}
