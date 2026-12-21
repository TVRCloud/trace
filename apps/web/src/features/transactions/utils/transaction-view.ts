import { localDate } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { type Overview, todayIn } from "@trace/shared/overview";
import { type Transaction, type TransactionType, dayLabel } from "@trace/shared/transactions";
import type { EntryPreset } from "./entry-preset";

// What the transaction detail (the receipt view) says. Pure, so the words stay the same in the panel and the sheet.

/** The direction in words, so the amount never relies on colour alone (the list's Spent / Received / Moved). */
export const DIRECTION: Record<TransactionType, string> = { expense: "Spent", income: "Received", transfer: "Moved" };

/** What a screen reader hears for the amount, direction first: "Spent ₹250.00", "Received ₹250.00", "Moved ₹250.00". */
export function spokenFigure(t: Pick<Transaction, "type" | "amount">): string {
  return `${DIRECTION[t.type]} ${formatMoney(t.amount)}`;
}

/** The account row's label: "Paid with" an expense, "Received in" an income; a transfer's two rows read "From" and "To". */
export const ACCOUNT_LABEL: Record<TransactionType, string> = { expense: "Paid with", income: "Received in", transfer: "From" };

/** The review state under the amount while a captured payment waits (the Confirm button says what to do). */
export const WAITING_TEXT = "Waiting for review";

/** The time of day in the person's time zone, "2:32 pm"; the device's zone when the saved one is unknown. */
export function timeOfDay(atMs: number, timeZone?: string): string {
  const options: Intl.DateTimeFormatOptions = { hour: "numeric", minute: "2-digit", hour12: true };
  let parts: Intl.DateTimeFormatPart[];
  try {
    parts = new Intl.DateTimeFormat("en-IN", { ...options, timeZone }).formatToParts(atMs);
  } catch {
    // An unknown zone name throws a RangeError: fall back to the device's zone rather than show nothing.
    parts = new Intl.DateTimeFormat("en-IN", options).formatToParts(atMs);
  }
  const part = (type: Intl.DateTimeFormatPartTypes) => parts.find((p) => p.type === type)?.value ?? "";
  return `${part("hour")}:${part("minute")} ${part("dayPeriod").toLowerCase()}`;
}

/** When it happened: "Today, 2:32 pm", "Yesterday, 9:05 am", "28 November, 2:32 pm" (the year when it isn't this one). */
export function whenText(t: Pick<Transaction, "localDate" | "occurredAt">, today: string, timeZone?: string): string {
  return `${dayLabel(t.localDate, today)}, ${timeOfDay(t.occurredAt, timeZone)}`;
}

/** The calendar day of a moment in the person's time zone (YYYY-MM-DD); the device's day when the zone is unknown. */
export function dayIn(atMs: number, timeZone?: string): string {
  try {
    if (timeZone) return todayIn(timeZone, new Date(atMs));
  } catch {
    // An unknown zone name throws a RangeError: the device's day is the closest honest answer.
  }
  return localDate(new Date(atMs));
}

/** Any moment, day first: "Today, 3:10 pm" (the last change). */
export function momentText(atMs: number, today: string, timeZone?: string): string {
  return `${dayLabel(dayIn(atMs, timeZone), today)}, ${timeOfDay(atMs, timeZone)}`;
}

/** Where the row came from: "Captured from SMS · HDFC", "Captured from a bank notification", "Added by you". */
export function sourceText(source: string, bank?: string | null): string {
  const from = source === "sms" ? "SMS" : source === "notification" ? "a bank notification" : null;
  if (!from) return "Added by you";
  return bank ? `Captured from ${from} · ${bank}` : `Captured from ${from}`;
}

/**
 * The source row: the label and value in the grouped list. "Captured · SMS · HDFC" is split as label "Captured" and
 * value "SMS · HDFC"; a manual entry reads "Added" and "Added by you".
 */
export function sourceRow(source: string, bank?: string | null): { label: string; value: string } {
  const from = source === "sms" ? "SMS" : source === "notification" ? "Notification" : null;
  if (!from) return { label: "Added", value: "Added by you" };
  return { label: "Captured", value: bank ? `${from} · ${bank}` : from };
}

/**
 * The grey line under a row's title: "Food · HDFC · SMS". A transfer reads "From to To", with "Moved" before it only when a payee is the title; a captured payment
 * not yet confirmed says "Waiting for review" in place of its source. A manual entry adds no source.
 */
export function rowMeta(t: Pick<Transaction, "type" | "source" | "reviewStatus"> & { payee?: string | null }, parts: { category?: string; account: string; toAccount?: string }): string {
  return rowParts(t, parts)
    .filter(Boolean)
    .join(" · ");
}

/** The facts of `rowMeta` one by one: what it is, where, and where it came from (null when entered by hand). */
function rowParts(t: Pick<Transaction, "type" | "source" | "reviewStatus"> & { payee?: string | null }, parts: { category?: string; account: string; toAccount?: string }) {
  const where = t.type === "transfer" ? `${parts.account} to ${parts.toAccount ?? "Account"}` : parts.account;
  // The title already says "Moved" when there is no payee, so the line then shows only the accounts.
  const kind = t.type === "transfer" ? (t.payee ? "Moved" : undefined) : parts.category;
  const source = t.reviewStatus === "unreviewed" ? "Waiting for review" : t.source === "sms" ? "SMS" : t.source === "notification" ? "Notification" : null;
  return [kind, where, source] as const;
}

/**
 * The same facts as three ledger columns for a wide list: what it is, where, and the last one (a waiting edit, where it
 * came from, else the note). Always three, so the columns stay put from row to row; a missing fact is an empty string.
 */
export function rowCells(
  t: Pick<Transaction, "type" | "source" | "reviewStatus" | "note"> & { payee?: string | null },
  parts: { category?: string; account: string; toAccount?: string },
  sending = false,
): [string, string, string] {
  const [kind, where, source] = rowParts(t, parts);
  return [kind ?? "", where, sending ? "Sending…" : (source ?? t.note ?? "")];
}

/**
 * The facts as two dense ledger columns: what it is, and where with the extra fact after it ("HDFC · SMS", "HDFC ·
 * lunch with Ana"). Always two, so the columns stay put; a missing fact is an empty string.
 */
export function rowCellsDense(
  t: Pick<Transaction, "type" | "source" | "reviewStatus" | "note"> & { payee?: string | null },
  parts: { category?: string; account: string; toAccount?: string },
  sending = false,
): [string, string] {
  const [kind, where, last] = rowCells(t, parts, sending);
  return [kind, [where, last].filter(Boolean).join(" · ")];
}

/** An account in one short line: "HDFC •• 2499" (bank and last digits), else its name with the digits when it has them. */
export function accountLine(account: { name: string }, bank?: string | null, digits?: string | null): string {
  return [bank ?? account.name, digits ? `•• ${digits}` : null].filter(Boolean).join(" ");
}

/**
 * "₹4,210 on Food this month", from the Overview already in memory (no request of its own). Only for spending in
 * the Overview's month; null when there is nothing to say.
 */
export function categoryMonthText(
  overview: Pick<Overview, "today" | "byCategory"> | undefined,
  t: Pick<Transaction, "type" | "categoryId" | "localDate">,
  categoryName: string | undefined,
): string | null {
  if (!overview || t.type !== "expense" || !t.categoryId || !categoryName) return null;
  if (t.localDate.slice(0, 7) !== overview.today.slice(0, 7)) return null;
  const spent = overview.byCategory.find((c) => c.categoryId === t.categoryId)?.spent;
  if (!spent) return null;
  return `${formatMoney(spent, { whole: true })} on ${categoryName} this month`;
}

/** The short reference shown beside the copy button: the id's last 8 characters (its random part in a UUIDv7). */
export function shortReference(id: string): string {
  return id.replace(/-/g, "").slice(-8);
}

/** Whether the row was changed after it was added (a minute's grace, so the first save's own write doesn't count). */
export function wasEdited(t: Pick<Transaction, "createdAt" | "updatedAt">): boolean {
  return t.updatedAt - t.createdAt > 60_000;
}

/**
 * New entry preset to add the same thing again: type, amount, what it was for, the category and accounts. The date
 * is left to today. An archived account or category is left out, so the form falls back to its defaults.
 */
export function duplicatePreset(
  t: Pick<Transaction, "type" | "amount" | "accountId" | "toAccountId" | "categoryId" | "payee">,
  live: { accountIds: ReadonlySet<string>; categoryIds: ReadonlySet<string> },
): EntryPreset {
  const account = (id: string | null) => (id && live.accountIds.has(id) ? id : undefined);
  return {
    type: t.type,
    amount: t.amount,
    accountId: account(t.accountId),
    toAccountId: t.type === "transfer" ? account(t.toAccountId) : undefined,
    categoryId: t.type !== "transfer" && t.categoryId && live.categoryIds.has(t.categoryId) ? t.categoryId : undefined,
    payee: t.payee ?? undefined,
  };
}
