import { localDate } from "./accounts";
import { parseAmount } from "./money";
import {
  type CreateTransactionInput,
  type Transaction,
  type TransactionType,
  type UpdateTransactionInput,
  amountToText,
} from "./transactions";
import { createTransactionSchema, updateTransactionSchema } from "./transactions-schemas";

// The New entry form works in text (what people type); these turn it into API
// input and back, the same way on web and mobile.

export type TransactionFormValues = {
  type: TransactionType;
  /** Rupees as typed, e.g. "250.5". */
  amount: string;
  accountId: string;
  toAccountId: string;
  categoryId: string;
  /** YYYY-MM-DD, the person's day. */
  date: string;
  payee: string;
  note: string;
};

export type TransactionFormErrors = Partial<Record<keyof TransactionFormValues | "form", string>>;

export function emptyTransactionForm(accountId = "", today = localDate()): TransactionFormValues {
  return { type: "expense", amount: "", accountId, toAccountId: "", categoryId: "", date: today, payee: "", note: "" };
}

export function transactionFormFrom(t: Transaction): TransactionFormValues {
  return {
    type: t.type,
    amount: amountToText(t.amount),
    accountId: t.accountId,
    toAccountId: t.toAccountId ?? "",
    categoryId: t.categoryId ?? "",
    date: t.localDate,
    payee: t.payee ?? "",
    note: t.note ?? "",
  };
}

/**
 * The moment to store: now for today; for another day, that day at the
 * current time of day (the old app kept the time when the date changed). When
 * editing without changing the date, the original moment stays. `today` is the
 * person's today (their settings time zone); it defaults to the device's day.
 */
export function occurredAtFor(date: string, now = new Date(), original?: { localDate: string; occurredAt: number }, today = localDate(now)): number {
  if (original && original.localDate === date) return original.occurredAt;
  if (date === today) return now.getTime();
  const [y, m, d] = date.split("-").map(Number);
  const at = new Date(now);
  at.setFullYear(y ?? now.getFullYear(), (m ?? 1) - 1, d ?? 1);
  return at.getTime();
}

const FIELD_FOR_PATH: Record<string, keyof TransactionFormValues> = {
  amount: "amount",
  accountId: "accountId",
  toAccountId: "toAccountId",
  categoryId: "categoryId",
  localDate: "date",
  occurredAt: "date",
  payee: "payee",
  note: "note",
  type: "type",
};

/** API or schema issues as form errors, one per field (the first wins). */
export function transactionErrors(issues: readonly { path: string | PropertyKey[]; message: string }[]): TransactionFormErrors {
  const errors: TransactionFormErrors = {};
  for (const issue of issues) {
    const path = Array.isArray(issue.path) ? issue.path.join(".") : String(issue.path);
    const field = FIELD_FOR_PATH[path] ?? "form";
    errors[field] ??= issue.message;
  }
  return errors;
}

type Parsed<T> = { ok: true; input: T } | { ok: false; errors: TransactionFormErrors };

function common(values: TransactionFormValues, original?: Transaction, today?: string) {
  const amount = parseAmount(values.amount);
  return {
    type: values.type,
    amount: amount ?? 0,
    accountId: values.accountId,
    toAccountId: values.type === "transfer" ? values.toAccountId || null : null,
    categoryId: values.type === "transfer" ? null : values.categoryId || null,
    localDate: values.date,
    occurredAt: occurredAtFor(values.date, new Date(), original, today),
    payee: values.payee.trim() || null,
    note: values.note.trim() || null,
  };
}

export function toCreateTransaction(values: TransactionFormValues, id: string, today?: string): Parsed<CreateTransactionInput> {
  if (!values.accountId) return { ok: false, errors: { accountId: "Pick an account." } };
  const input = { id, ...common(values, undefined, today) };
  const result = createTransactionSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: transactionErrors(result.error.issues) };
}

/** Only what changed. `null` input: nothing to save. */
export function toUpdateTransaction(values: TransactionFormValues, original: Transaction, today?: string): Parsed<UpdateTransactionInput | null> {
  const next = common(values, original, today);
  const input: UpdateTransactionInput = {};
  for (const key of Object.keys(next) as (keyof typeof next)[]) {
    if (next[key] !== original[key]) (input as Record<string, unknown>)[key] = next[key];
  }
  if (!Object.keys(input).length) return { ok: true, input: null };
  const check = createTransactionSchema.safeParse({ ...original, ...next });
  if (!check.success) return { ok: false, errors: transactionErrors(check.error.issues) };
  const result = updateTransactionSchema.safeParse(input);
  return result.success ? { ok: true, input } : { ok: false, errors: transactionErrors(result.error.issues) };
}
