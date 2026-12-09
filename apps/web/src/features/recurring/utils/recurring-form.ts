import { localDate } from "@trace/shared/accounts";
import { amountInputValue, parseAmount } from "@trace/shared/money";
import {
  type CreateRecurringInput,
  type RecurringSeries,
  type RecurringUnit,
  type UpdateRecurringInput,
  createRecurringSchema,
  updateRecurringSchema,
} from "@trace/shared/recurring";
import type { TransactionType } from "@trace/shared/transactions";

export type RecurringFormValues = {
  type: TransactionType;
  /** Rupees as typed, e.g. "250.5". */
  amount: string;
  accountId: string;
  toAccountId: string;
  categoryId: string;
  payee: string;
  note: string;
  /** A whole number as typed. */
  every: string;
  unit: RecurringUnit;
  startDate: string;
  /** Empty when it never ends. */
  endDate: string;
  autoPost: boolean;
};

export type RecurringFormErrors = Partial<Record<keyof RecurringFormValues | "form", string>>;

export function emptyRecurringForm(accountId = "", today = localDate()): RecurringFormValues {
  return { type: "expense", amount: "", accountId, toAccountId: "", categoryId: "", payee: "", note: "", every: "1", unit: "month", startDate: today, endDate: "", autoPost: false };
}

export function recurringFormFrom(s: RecurringSeries): RecurringFormValues {
  return {
    type: s.type,
    amount: amountInputValue(s.amount),
    accountId: s.accountId,
    toAccountId: s.toAccountId ?? "",
    categoryId: s.categoryId ?? "",
    payee: s.payee ?? "",
    note: s.note ?? "",
    every: String(s.every),
    unit: s.unit,
    startDate: s.startDate,
    endDate: s.endDate ?? "",
    autoPost: s.autoPost,
  };
}

/** API or schema issues as form errors, one per field (the first wins). */
export function recurringErrors(issues: readonly { path: string | PropertyKey[]; message: string }[]): RecurringFormErrors {
  const fields = new Set<string>(Object.keys(emptyRecurringForm()));
  const errors: RecurringFormErrors = {};
  for (const issue of issues) {
    const path = Array.isArray(issue.path) ? issue.path.join(".") : String(issue.path);
    const field = (fields.has(path) ? path : "form") as keyof RecurringFormErrors;
    errors[field] ??= issue.message;
  }
  return errors;
}

type Parsed<T> = { ok: true; input: T } | { ok: false; errors: RecurringFormErrors };

function common(v: RecurringFormValues) {
  const transfer = v.type === "transfer";
  return {
    type: v.type,
    amount: parseAmount(v.amount) ?? 0,
    accountId: v.accountId,
    toAccountId: transfer ? v.toAccountId || null : null,
    categoryId: transfer ? null : v.categoryId || null,
    payee: v.payee.trim() || null,
    note: v.note.trim() || null,
    every: v.every.trim() === "" ? 0 : Number(v.every),
    unit: v.unit,
    startDate: v.startDate,
    endDate: v.endDate || null,
    autoPost: v.autoPost,
  };
}

export function toCreateRecurring(values: RecurringFormValues, id: string): Parsed<CreateRecurringInput> {
  if (!values.accountId) return { ok: false, errors: { accountId: "Pick an account." } };
  const input = { id, ...common(values) };
  const result = createRecurringSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: recurringErrors(result.error.issues) };
}

/** Only what changed. `null` input: nothing to save. */
export function toUpdateRecurring(values: RecurringFormValues, original: RecurringSeries): Parsed<UpdateRecurringInput | null> {
  const next = common(values);
  const input: Record<string, unknown> = {};
  for (const key of Object.keys(next) as (keyof typeof next)[]) {
    if (next[key] !== original[key]) input[key] = next[key];
  }
  if (!Object.keys(input).length) return { ok: true, input: null };
  const check = createRecurringSchema.safeParse({ ...original, ...next });
  if (!check.success) return { ok: false, errors: recurringErrors(check.error.issues) };
  const result = updateRecurringSchema.safeParse(input);
  return result.success ? { ok: true, input: result.data } : { ok: false, errors: recurringErrors(result.error.issues) };
}
