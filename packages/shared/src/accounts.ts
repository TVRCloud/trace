import { z } from "zod";
import type { Paise } from "./money";

// Account rules shared by the API, web and mobile, so every side agrees on
// types, limits and messages. Balances are derived (ADR 0005): opening balance
// plus transactions. A negative balance means money owed (a credit card that
// has been spent on), the same sign rule the old app used.

/** In the order the type picker shows them. */
export const ACCOUNT_TYPES = ["bank", "cash", "wallet", "savings", "investment", "credit_card"] as const;
export type AccountType = (typeof ACCOUNT_TYPES)[number];

export const ACCOUNT_TYPE_LABELS: Record<AccountType, string> = {
  bank: "Bank account",
  cash: "Cash",
  wallet: "Wallet",
  savings: "Savings",
  investment: "Investment",
  credit_card: "Credit card",
};

/** Row colour per type (a `rowColors` key) when the account has no colour of its own. */
export const ACCOUNT_TYPE_COLORS: Record<AccountType, AccountColor> = {
  bank: "graphite",
  cash: "green",
  wallet: "amber",
  savings: "teal",
  investment: "yellow",
  credit_card: "purple",
};

/** Colours a person can pick: `rowColors` keys, so they work in light and dark. */
export const ACCOUNT_COLORS = ["blue", "green", "indigo", "teal", "amber", "red", "purple", "pink", "graphite", "yellow"] as const;
export type AccountColor = (typeof ACCOUNT_COLORS)[number];
/** The swatches the form offers (the old app's eight). */
export const ACCOUNT_SWATCHES = ["blue", "green", "indigo", "teal", "amber", "red", "purple", "pink"] as const satisfies readonly AccountColor[];

export const CARD_NETWORKS = ["visa", "mastercard", "amex", "rupay", "discover", "diners"] as const;
export type CardNetwork = (typeof CARD_NETWORKS)[number];
export const CARD_NETWORK_LABELS: Record<CardNetwork, string> = {
  visa: "Visa",
  mastercard: "Mastercard",
  amex: "American Express",
  rupay: "RuPay",
  discover: "Discover",
  diners: "Diners Club",
};

export const ACCOUNT_NAME_MAX = 100;
export const CARD_NAME_MAX = 60;
export const MATCH_DIGITS_MAX = 10;
/** Most accounts one person can have; keeps every list one cheap query. */
export const ACCOUNTS_MAX = 100;
/** ₹1,000 crore in paise: far past any real balance, well inside safe integers. */
export const AMOUNT_MAX: Paise = 1_000_000_000_000;

const lastFour = z.string().regex(/^\d{4}$/, "Use exactly 4 digits for the last digits, like 1234.");
const day = (what: string) =>
  z.number().int().min(1, `The ${what} day is a day of the month, 1 to 31.`).max(31, `The ${what} day is a day of the month, 1 to 31.`);

export const cardDetailsSchema = z.object({
  network: z.enum(CARD_NETWORKS).nullable(),
  nameOnCard: z.string().trim().max(CARD_NAME_MAX, `Keep it under ${CARD_NAME_MAX} characters.`).nullable(),
  lastFour: lastFour.nullable(),
  creditLimit: z.number().int().positive("Enter the credit limit as an amount, like 150000.").max(AMOUNT_MAX).nullable(),
  billDay: day("billing").nullable(),
  dueDay: day("due").nullable(),
});
export type CardDetails = z.infer<typeof cardDetailsSchema>;

const name = z
  .string()
  .trim()
  .min(1, "Give the account a name.")
  .max(ACCOUNT_NAME_MAX, `Keep it under ${ACCOUNT_NAME_MAX} characters.`);
const openingBalance = z.number().int().min(-AMOUNT_MAX).max(AMOUNT_MAX);
const matchDigits = z.array(lastFour).max(MATCH_DIGITS_MAX, `Add at most ${MATCH_DIGITS_MAX}.`);

/** POST /api/accounts. The app makes the id (UUIDv7), so a retried create can't duplicate. */
export const createAccountSchema = z.object({
  id: z.uuid(),
  name,
  type: z.enum(ACCOUNT_TYPES),
  openingBalance: openingBalance.default(0),
  color: z.enum(ACCOUNT_COLORS).nullable().default(null),
  card: cardDetailsSchema.nullable().default(null),
  matchDigits: matchDigits.default([]),
});
export type CreateAccountInput = z.input<typeof createAccountSchema>;

/** PATCH /api/accounts/:id. Only the fields sent change; the type is fixed once created. */
export const updateAccountSchema = z
  .object({
    name,
    openingBalance,
    color: z.enum(ACCOUNT_COLORS).nullable(),
    card: cardDetailsSchema.nullable(),
    matchDigits,
    archived: z.boolean(),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateAccountInput = z.infer<typeof updateAccountSchema>;

export const reorderAccountsSchema = z.object({
  ids: z.array(z.uuid()).min(1).max(ACCOUNTS_MAX),
});

/** An account as the API returns it. */
export type Account = {
  id: string;
  name: string;
  type: AccountType;
  openingBalance: Paise;
  balance: Paise;
  color: AccountColor | null;
  sortOrder: number;
  archivedAt: number | null;
  createdAt: number;
  updatedAt: number;
  /** Whether any transaction uses it; only accounts without any can be deleted. */
  hasTransactions: boolean;
  card: CardDetails | null;
  matchDigits: string[];
};

/** The colour to draw an account in: its own, else its type's. */
export function accountColor(account: Pick<Account, "type" | "color">): AccountColor {
  return account.color ?? ACCOUNT_TYPE_COLORS[account.type];
}

/** Cards and anything below zero are money owed ("What you owe"). */
export function accountOwes(account: Pick<Account, "type" | "balance">): boolean {
  return account.type === "credit_card" || account.balance < 0;
}

/** Subtitle under the name: the type, plus the card's last digits when known. */
export function accountSubtitle(account: Pick<Account, "type" | "card" | "matchDigits">): string {
  const digits = account.card?.lastFour ?? account.matchDigits[0];
  const label = ACCOUNT_TYPE_LABELS[account.type];
  return digits ? `${label} ending ${digits}` : label;
}

export type NetWorthPart = "cash" | "savings" | "investments" | "other" | "owed";
export const NET_WORTH_PART_LABELS: Record<NetWorthPart, string> = {
  cash: "Cash and bank",
  savings: "Savings",
  investments: "Investments",
  other: "Other assets",
  owed: "Owed",
};

export type NetWorth = { total: Paise; own: Paise; owed: Paise; parts: Record<NetWorthPart, Paise> };

/** Net worth from live (not archived) accounts, split for the hero's bar. Owed is positive. */
export function netWorthOf(accounts: readonly Pick<Account, "type" | "balance" | "archivedAt">[]): NetWorth {
  const parts: Record<NetWorthPart, Paise> = { cash: 0, savings: 0, investments: 0, other: 0, owed: 0 };
  for (const a of accounts) {
    if (a.archivedAt !== null) continue;
    if (accountOwes(a)) parts.owed += Math.max(0, -a.balance);
    else if (a.type === "bank" || a.type === "cash" || a.type === "wallet") parts.cash += a.balance;
    else if (a.type === "savings") parts.savings += a.balance;
    else if (a.type === "investment") parts.investments += a.balance;
    else parts.other += a.balance;
  }
  // A card in credit (balance above 0) still counts as money you have.
  const cardCredit = accounts
    .filter((a) => a.archivedAt === null && a.type === "credit_card" && a.balance > 0)
    .reduce((sum, a) => sum + a.balance, 0);
  parts.other += cardCredit;
  const own = parts.cash + parts.savings + parts.investments + parts.other;
  return { total: own - parts.owed, own, owed: parts.owed, parts };
}

export type CardUsage = { used: Paise; available: Paise; ratio: number; level: "low" | "mid" | "high"; over: boolean };

/**
 * How much of a card's limit is used. Under 30% is the healthy range credit
 * bureaus (CIBIL) recommend; 70% and above is high.
 */
export function cardUsage(balance: Paise, limit: Paise): CardUsage {
  const used = Math.max(0, -balance);
  const ratio = limit > 0 ? used / limit : 0;
  return {
    used,
    available: Math.max(0, limit - used),
    ratio,
    level: ratio < 0.3 ? "low" : ratio < 0.7 ? "mid" : "high",
    over: used > limit,
  };
}

/** "5th", "22nd": for "Bill due on the 5th". */
export function ordinalDay(day: number): string {
  const tens = day % 100;
  if (tens >= 11 && tens <= 13) return `${day}th`;
  const suffix = ({ 1: "st", 2: "nd", 3: "rd" } as Record<number, string>)[day % 10] ?? "th";
  return `${day}${suffix}`;
}

/** Splits "1234, 5678 9012" into digit groups; the schema checks each one. */
export function parseMatchDigits(text: string): string[] {
  return text
    .split(/[\s,]+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

/** Net worth ranges for the hero's switch, and how many days each covers (null: all). */
export const NET_WORTH_RANGES = { "1M": 30, "3M": 91, "1Y": 365, All: null } as const;
export type NetWorthRange = keyof typeof NET_WORTH_RANGES;

/**
 * Net worth per day, oldest first, ending today. Built backwards from today's
 * total using each day's net change (the API returns only days with changes).
 * `from` and `to` are local dates (YYYY-MM-DD).
 */
export function netWorthSeries(
  current: Paise,
  deltas: readonly { date: string; delta: Paise }[],
  from: string,
  to: string,
): { date: string; value: Paise }[] {
  const byDate = new Map(deltas.map((d) => [d.date, d.delta]));
  const out: { date: string; value: Paise }[] = [];
  let value = current;
  for (let date = to; date >= from; date = addDays(date, -1)) {
    out.push({ date, value });
    value -= byDate.get(date) ?? 0;
  }
  return out.reverse();
}

/** Adds days to a YYYY-MM-DD date, in UTC so it never shifts by a time zone. */
export function addDays(date: string, days: number): string {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Today (or `date`) as YYYY-MM-DD in this device's time zone. */
export function localDate(date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}
