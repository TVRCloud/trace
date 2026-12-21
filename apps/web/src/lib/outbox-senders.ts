import type { CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import type { CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import type { CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import type { CreateRecurringInput, UpdateRecurringInput } from "@trace/shared/recurring";
import type { UpdateSettingsInput } from "@trace/shared/settings";
import type { CreateTransactionInput, UpdateTransactionInput } from "@trace/shared/transactions";
import { api } from "./api-client";
import { withKey } from "./idempotency-key";
import { createCategory, updateCategory } from "./categories";
import type { OutboxEntry, OutboxKind } from "./outbox-queue";
import { createRecurring, updateRecurring } from "./recurring";
import { baseOptions, request } from "./request";
import { saveSettings } from "./settings";
import { MONEY_KEYS, createTransaction, updateTransaction } from "./transactions";

// How each queued save is sent, and what it refreshes once it lands. Account
// and budget calls are written here (not imported from their features): the
// shared layer never imports a feature, and the list must send even when that
// feature's page was never opened.

const write = { write: true } as const;

/**
 * Sends one queued save; throws an ApiError when it doesn't land. Every try of the same entry sends the same
 * Idempotency-Key (`sendKey`, renewed whenever the entry's body or standing changes), so a try that landed but was
 * never answered is not run again.
 */
export function sendEntry(entry: OutboxEntry): Promise<void> {
  return withKey(entry.sendKey ?? entry.key, () => sendEntryNow(entry));
}

async function sendEntryNow(entry: OutboxEntry): Promise<void> {
  const id = entry.entityId ?? "";
  switch (entry.kind) {
    case "transaction.create":
      await createTransaction(entry.input as CreateTransactionInput);
      return;
    case "transaction.update":
      await updateTransaction(id, entry.input as UpdateTransactionInput, entry.base);
      return;
    case "account.create":
      await request(() => api.api.accounts.$post({ json: entry.input as CreateAccountInput }), write);
      return;
    case "account.update":
      await request(() => api.api.accounts[":id"].$patch({ param: { id }, json: entry.input as UpdateAccountInput }, baseOptions(entry.base)), write);
      return;
    case "budget.create":
      await request(() => api.api.budgets.$post({ json: entry.input as CreateBudgetInput }), write);
      return;
    case "budget.update":
      await request(() => api.api.budgets[":id"].$patch({ param: { id }, json: entry.input as UpdateBudgetInput }, baseOptions(entry.base)), write);
      return;
    case "recurring.create":
      await createRecurring(entry.input as CreateRecurringInput);
      return;
    case "recurring.update":
      await updateRecurring(id, entry.input as UpdateRecurringInput, entry.base);
      return;
    case "category.create":
      await createCategory(entry.input as CreateCategoryInput);
      return;
    case "category.update":
      await updateCategory(id, entry.input as UpdateCategoryInput, entry.base);
      return;
    case "settings.update":
      await saveSettings(entry.input as UpdateSettingsInput, entry.base);
      return;
  }
}

/** The queries each kind of save moves (performance rule 1: only those). */
export const OUTBOX_REFRESH: Record<OutboxKind, readonly (readonly string[])[]> = {
  "transaction.create": MONEY_KEYS,
  "transaction.update": MONEY_KEYS,
  "account.create": [["accounts"], ["overview"], ["plan"]],
  "account.update": [["accounts"], ["overview"], ["plan"]],
  "budget.create": [["budgets"], ["overview"], ["plan"]],
  "budget.update": [["budgets"], ["overview"], ["plan"]],
  "recurring.create": [["recurring"], ["overview"], ["plan"]],
  "recurring.update": [["recurring"], ["overview"], ["plan"]],
  "category.create": [["categories"], ["plan"]],
  "category.update": [["categories"], ["plan"]],
  "settings.update": [["settings"], ["overview"], ["budgets"], ["weekly-review"], ["plan"]],
};
