import type { Account } from "@trace/shared/accounts";
import type { Budget } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import type { Bucket } from "@trace/shared/money-plan-schemas";

// Buckets on categories (ADR 0036): need, want, savings, or null ("not
// sorted"). The setup sheet, the category form and Plan's budget groups
// read them through these.

export const BUCKETS: readonly Bucket[] = ["need", "want", "savings"];
/** One category's bucket, as a choice: "Need", "Want", "Savings". */
export const BUCKET_LABELS: Record<Bucket, string> = { need: "Need", want: "Want", savings: "Savings" };
/** A group of them: "Needs", "Wants", "Savings". */
export const BUCKET_GROUP_LABELS: Record<Bucket, string> = { need: "Needs", want: "Wants", savings: "Savings" };
/** Row colour keys (tokens), always shown with the words beside them, never colour alone. */
export const BUCKET_COLORS: Record<Bucket | "unsorted", string> = {
  need: "var(--t-row-indigo)",
  want: "var(--t-row-amber)",
  savings: "var(--t-row-green)",
  unsorted: "var(--t-row-graphite)",
};

type WithBucket = Pick<Category, "id"> & { bucket?: Bucket | null };

/** A category's bucket; null (or a category from before buckets) is not sorted. */
export function bucketOf(category: WithBucket | undefined): Bucket | null {
  return category?.bucket ?? null;
}

/** Expense categories in each bucket, in category order, with "not sorted" last. */
export function categoriesByBucket<C extends WithBucket & Pick<Category, "kind" | "archivedAt" | "sortOrder">>(categories: readonly C[]): { bucket: Bucket | null; items: C[] }[] {
  const live = categories.filter((c) => c.kind === "expense" && c.archivedAt === null).sort((a, b) => a.sortOrder - b.sortOrder);
  return [...BUCKETS, null].map((bucket) => ({ bucket, items: live.filter((c) => bucketOf(c) === bucket) }));
}

/** This month's budgets grouped by their category's bucket, in bucket order; empty groups are left out. */
export function budgetsByBucket(budgets: readonly Budget[], categories: ReadonlyMap<string, WithBucket>): { bucket: Bucket | null; budgets: Budget[] }[] {
  return [...BUCKETS, null]
    .map((bucket) => ({ bucket, budgets: budgets.filter((b) => bucketOf(categories.get(b.categoryId)) === bucket) }))
    .filter((g) => g.budgets.length > 0);
}

/** The bucket changes the setup sheet sends in one batch: only categories whose bucket moved. */
export function bucketChanges(original: ReadonlyMap<string, Bucket | null>, edited: ReadonlyMap<string, Bucket | null>): { id: string; bucket: Bucket | null }[] {
  const items: { id: string; bucket: Bucket | null }[] = [];
  for (const [id, bucket] of edited) if ((original.get(id) ?? null) !== bucket) items.push({ id, bucket });
  return items;
}

type SavingsAccount = Pick<Account, "id" | "type" | "archivedAt"> & { countsAsSavings?: boolean };

/** Accounts the setup offers as savings: live savings and investment accounts, and any other already counted. */
export function savingsCandidates<A extends SavingsAccount>(accounts: readonly A[]): A[] {
  return accounts.filter((a) => a.archivedAt === null && a.type !== "credit_card" && (a.type === "savings" || a.type === "investment" || a.countsAsSavings === true));
}

/** Default categories the plan adds for existing people who lack them (never created silently). */
export const PLAN_DEFAULTS = [
  { id: "investments" as const, name: "Investments", bucket: "savings" as const },
  { id: "emi" as const, name: "EMI", bucket: "need" as const },
];

/** Which of Investments and EMI are missing from the person's expense categories (by name, any case, archived count as present). */
export function missingPlanDefaults(categories: readonly Pick<Category, "kind" | "name">[]): typeof PLAN_DEFAULTS {
  const names = new Set(categories.filter((c) => c.kind === "expense").map((c) => c.name.trim().toLowerCase()));
  return PLAN_DEFAULTS.filter((d) => !names.has(d.name.toLowerCase()));
}
