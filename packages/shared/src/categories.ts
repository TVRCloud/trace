import { z } from "zod";
import { ACCOUNT_COLORS, type AccountColor } from "./accounts";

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
] as const;
export type CategoryIcon = (typeof CATEGORY_ICONS)[number];

/** Defaults, from the old app's category style map (names, icons, colours). */
export const DEFAULT_CATEGORIES: readonly { kind: CategoryKind; name: string; icon: CategoryIcon; color: AccountColor }[] = [
  { kind: "expense", name: "Food", icon: "utensils", color: "amber" },
  { kind: "expense", name: "Groceries", icon: "basket", color: "green" },
  { kind: "expense", name: "Shopping", icon: "bag", color: "purple" },
  { kind: "expense", name: "Transport", icon: "car", color: "blue" },
  { kind: "expense", name: "Fuel", icon: "fuel", color: "blue" },
  { kind: "expense", name: "Travel", icon: "plane", color: "teal" },
  { kind: "expense", name: "Entertainment", icon: "film", color: "pink" },
  { kind: "expense", name: "Subscriptions", icon: "repeat", color: "pink" },
  { kind: "expense", name: "Bills", icon: "receipt", color: "yellow" },
  { kind: "expense", name: "Utilities", icon: "zap", color: "yellow" },
  { kind: "expense", name: "Rent", icon: "home", color: "indigo" },
  { kind: "expense", name: "Health", icon: "heart", color: "red" },
  { kind: "expense", name: "Education", icon: "school", color: "indigo" },
  { kind: "expense", name: "Other", icon: "tag", color: "graphite" },
  { kind: "income", name: "Salary", icon: "briefcase", color: "green" },
  { kind: "income", name: "Other income", icon: "arrow-down", color: "green" },
];

export const CATEGORY_NAME_MAX = 40;
export const CATEGORIES_MAX = 200;

const name = z.string().trim().min(1, "Give the category a name.").max(CATEGORY_NAME_MAX, `Keep it under ${CATEGORY_NAME_MAX} characters.`);

export const createCategorySchema = z.object({
  id: z.uuid(),
  kind: z.enum(CATEGORY_KINDS),
  name,
  icon: z.enum(CATEGORY_ICONS).default("tag"),
  color: z.enum(ACCOUNT_COLORS).default("graphite"),
});
export type CreateCategoryInput = z.input<typeof createCategorySchema>;

export const updateCategorySchema = z
  .object({ name, icon: z.enum(CATEGORY_ICONS), color: z.enum(ACCOUNT_COLORS), archived: z.boolean() })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateCategoryInput = z.infer<typeof updateCategorySchema>;

export type Category = {
  id: string;
  kind: CategoryKind;
  name: string;
  icon: CategoryIcon;
  color: AccountColor;
  sortOrder: number;
  archivedAt: number | null;
  /** Last change (Unix ms): send it back as `X-Base-Updated-At` to catch edits from another device (ADR 0032). */
  updatedAt?: number;
};

/** Live categories of a kind, in order, for pickers. */
export function pickable(categories: readonly Category[], kind: CategoryKind): Category[] {
  return categories.filter((c) => c.kind === kind && c.archivedAt === null).sort((a, b) => a.sortOrder - b.sortOrder);
}
