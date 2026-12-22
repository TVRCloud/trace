import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";

/**
 * What Quick add starts with: the first category (the order the person set in Categories) and the account used last on
 * this device, else the first live account. `""` while there is none (the form then reports it when added).
 */
export function quickAddDefaults(categories: readonly Pick<Category, "id">[], accounts: readonly Pick<Account, "id" | "archivedAt">[], lastAccountId: string | null): { categoryId: string; accountId: string } {
  const live = accounts.filter((a) => a.archivedAt === null);
  return { categoryId: categories[0]?.id ?? "", accountId: live.find((a) => a.id === lastAccountId)?.id ?? live[0]?.id ?? "" };
}
