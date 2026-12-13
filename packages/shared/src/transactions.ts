import { addDays } from "./dates";
import { type Paise, amountInputValue } from "./money";

export type { CreateTransactionInput, ListTransactionsQuery, UpdateTransactionInput } from "./transactions-schemas";

// Transactions (issue #20): expense, income and transfer. Amounts are always
// positive paise; the type says which way money moved (ADR 0005).

export const TRANSACTION_TYPES = ["expense", "income", "transfer"] as const;
export type TransactionType = (typeof TRANSACTION_TYPES)[number];
export const PAYEE_MAX = 100;
export const NOTE_MAX = 500;
export const PAGE_SIZE = 30;

type Shape = { type: TransactionType; accountId: string; toAccountId: string | null; categoryId: string | null };

/** The database's shape rule, with messages: transfers have two accounts and no category; the rest have a category. */
export function shapeIssues(t: Shape): { path: string; message: string }[] {
  if (t.type === "transfer") {
    if (!t.toAccountId) return [{ path: "toAccountId", message: "Pick the account the money goes to." }];
    if (t.toAccountId === t.accountId) return [{ path: "toAccountId", message: "Pick a different account to move money to." }];
    return [];
  }
  return t.categoryId ? [] : [{ path: "categoryId", message: "Pick a category." }];
}


export type Transaction = {
  id: string;
  type: TransactionType;
  amount: Paise;
  accountId: string;
  toAccountId: string | null;
  categoryId: string | null;
  occurredAt: number;
  localDate: string;
  payee: string | null;
  note: string | null;
  source: string;
  /** "unreviewed" for a captured payment not yet confirmed in Review; null for ones you added. */
  reviewStatus: "unreviewed" | "confirmed" | null;
  createdAt: number;
  updatedAt: number;
};

export type TransactionPage = { items: Transaction[]; nextCursor: string | null };

/** Keyset cursor for the list, newest first: the last row's date, time and id. */
export function encodeCursor(t: Pick<Transaction, "localDate" | "occurredAt" | "id">): string {
  return `${t.localDate}|${t.occurredAt}|${t.id}`;
}

export function decodeCursor(cursor: string): { localDate: string; occurredAt: number; id: string } | null {
  const [localDate, at, id] = cursor.split("|");
  const occurredAt = Number(at);
  if (!localDate || !id || !/^\d{4}-\d{2}-\d{2}$/.test(localDate) || !Number.isSafeInteger(occurredAt)) return null;
  return { localDate, occurredAt, id };
}

/** Money in (+) or out (−) of the books for totals; transfers move money between your accounts, so 0. */
export function signedAmount(t: Pick<Transaction, "type" | "amount">): Paise {
  return t.type === "income" ? t.amount : t.type === "expense" ? -t.amount : 0;
}

export type DayGroup<T> = { date: string; net: Paise; items: T[] };

/** Rows grouped by day in order, each with its net (income − spending; transfers excluded). */
export function groupByDay<T extends Pick<Transaction, "localDate" | "type" | "amount">>(items: readonly T[]): DayGroup<T>[] {
  const groups: DayGroup<T>[] = [];
  for (const t of items) {
    let group = groups.at(-1);
    if (!group || group.date !== t.localDate) {
      group = { date: t.localDate, net: 0, items: [] };
      groups.push(group);
    }
    group.items.push(t);
    group.net += signedAmount(t);
  }
  return groups;
}

const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const SHORT_MONTHS = MONTHS.map((m) => m.slice(0, 3));

/** A day header (old groupByDay): "Today", "Yesterday", "28 November", or with the year when it isn't this year. */
export function dayLabel(date: string, today: string): string {
  if (date === today) return "Today";
  if (date === addDays(today, -1)) return "Yesterday";
  const [y, m, d] = date.split("-").map(Number);
  const base = `${d} ${MONTHS[(m ?? 1) - 1]}`;
  return y === Number(today.slice(0, 4)) ? base : `${base} ${y}`;
}

/** A date chip: "Today", "Yesterday", "28 Nov 2026". */
export function shortDate(date: string, today: string): string {
  if (date === today) return "Today";
  if (date === addDays(today, -1)) return "Yesterday";
  const [y, m, d] = date.split("-").map(Number);
  return `${d} ${SHORT_MONTHS[(m ?? 1) - 1]} ${y}`;
}

export function monthName(month: number): string {
  return MONTHS[month - 1] ?? "";
}

/**
 * The amount keypad's rule (old applyKeypad): digits, one point, at most two
 * decimals and nine whole digits. Returns the new text, or null when the key
 * isn't allowed (the figure shakes).
 */
export function applyKeypad(text: string, key: string): string | null {
  if (key === "back") return text.slice(0, -1);
  if (key === ".") return text.includes(".") ? null : text === "" ? "0." : `${text}.`;
  if (!/^\d$/.test(key)) return null;
  const [whole = "", decimals] = text.split(".");
  if (decimals !== undefined) return decimals.length >= 2 ? null : text + key;
  if (whole === "0") return key;
  return whole.length >= 9 ? null : text + key;
}

/** Paise as keypad text ("250.5" style). */
export function amountToText(paise: Paise): string {
  return amountInputValue(paise);
}
