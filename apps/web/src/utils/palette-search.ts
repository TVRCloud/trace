import { shortDay } from "@trace/shared/dates";
import type { TransactionType } from "@trace/shared/transactions";

// Pure helpers for the command palette (⌘K): matching, the live search rules and how a found transaction reads.

/** Live transaction matches start from this many characters, wait this long after typing and show this many. */
export const LIVE_MIN_CHARS = 2;
export const LIVE_DELAY_MS = 200;
export const LIVE_LIMIT = 5;
/** The API's `q` limit. */
const QUERY_MAX = 100;

/** The text trimmed, inner spaces collapsed, cut to what the API accepts. */
export function normalizeQuery(text: string): string {
  return text.trim().replace(/\s+/g, " ").slice(0, QUERY_MAX);
}

/** Whether every word of `query` appears in one of the fields (any case). An empty query matches everything. */
export function matchesQuery(query: string, ...fields: (string | undefined)[]): boolean {
  const words = normalizeQuery(query).toLowerCase().split(" ").filter(Boolean);
  if (words.length === 0) return true;
  const haystack = fields.filter(Boolean).join(" ").toLowerCase();
  return words.every((w) => haystack.includes(w));
}

/** Up to `limit` items whose names (`names(item)`) match, in their own order. */
export function filterByName<T>(items: readonly T[], query: string, limit: number, names: (item: T) => (string | undefined)[]): T[] {
  const out: T[] = [];
  for (const item of items) {
    if (matchesQuery(query, ...names(item))) out.push(item);
    if (out.length >= limit) break;
  }
  return out;
}

/** Whether the input is long enough to ask the API for transactions. */
export function canSearchLive(text: string): boolean {
  return normalizeQuery(text).length >= LIVE_MIN_CHARS;
}

/** The /transactions search params that open the list with this text in its search box; none for empty text. */
export function transactionsSearch(text: string): { q?: string } {
  const q = normalizeQuery(text);
  return q ? { q } : {};
}

/** "15 Dec" for a YYYY-MM-DD date ("15 Dec 2025" outside `today`'s year); the date as given when it is not one. */
export function shortDate(localDate: string, today: string): string {
  if (Number.isNaN(new Date(`${localDate}T00:00:00Z`).getTime())) return localDate;
  return shortDay(localDate, today);
}

/** The amount as a list shows it: a minus for money out, a plus for money in, none for a transfer. `money` formats paise. */
export function signedAmount(type: TransactionType, amount: number, money: (paise: number) => string): string {
  const text = money(amount);
  return type === "expense" ? `−${text}` : type === "income" ? `+${text}` : text;
}

/** The Settings sections the palette jumps to (ids from the settings page; its own list names them too). */
export const SETTINGS_SECTIONS = [
  { id: "region", label: "Currency and region", hint: "Currency, time zone, week start", keywords: ["locale", "timezone", "rupee"] },
  { id: "notifications", label: "Notification settings", hint: "What Trace may tell you", keywords: ["alerts", "reminders", "push", "email"] },
  { id: "appearance", label: "Appearance", hint: "Light, dark or system", keywords: ["theme", "look"] },
  { id: "bank-messages", label: "Bank message settings", hint: "What the Android app reads", keywords: ["sms", "texts"] },
  { id: "about", label: "About and account", hint: "Legal, sign out, delete account", keywords: ["privacy", "terms", "delete"] },
] as const;
