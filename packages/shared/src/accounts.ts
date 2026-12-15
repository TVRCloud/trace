import { type InstitutionId, institutionById, sameInstitution } from "./institutions";
import type { Paise } from "./money";

export type { CardDetails, CreateAccountInput, UpdateAccountInput } from "./accounts-schemas";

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

/** The 400 when a card shares a limit with a card from another bank (ADR 0028 amendment), on `card.shareLimitWith`. */
export const SHARE_LIMIT_BANK_MESSAGE = "Cards share a limit only with a card from the same bank.";


/** A card as the API returns it: the limit and days are the effective ones (the line's when it shares). */
export type AccountCard = {
  network: CardNetwork | null;
  nameOnCard: string | null;
  lastFour: string | null;
  /** The limit of the card's credit line: the same number on every card that shares it. */
  creditLimit: Paise | null;
  billDay: number | null;
  dueDay: number | null;
  /** Cards with the same id share one limit. */
  creditLineId: string;
  billTogether: boolean;
};

/** An account as the API returns it. */
export type Account = {
  id: string;
  name: string;
  type: AccountType;
  openingBalance: Paise;
  balance: Paise;
  color: AccountColor | null;
  /**
   * The bank or provider behind it, null when not known. The API always sends it; optional here only so code written
   * before it existed still compiles.
   */
  institution?: InstitutionId | null;
  sortOrder: number;
  archivedAt: number | null;
  createdAt: number;
  updatedAt: number;
  /**
   * Whether any live (not deleted) transaction uses it, incoming transfers included. Exactly the rule
   * `DELETE /api/accounts/{id}` enforces: show Delete only when this is false. Deleting removes the account's deleted
   * transactions (the Undo trash) for good.
   */
  hasTransactions: boolean;
  card: AccountCard | null;
  matchDigits: string[];
  /**
   * Money moved into it counts as saved in the plan, and money moved out to a spending account as taken out of
   * savings (ADR 0036). The API always sends it; optional only so code written before it still compiles.
   */
  countsAsSavings?: boolean;
};

/** The starting value of "Counts as savings" for a new account: investment accounts only (a salary account is often typed Savings). */
export const defaultCountsAsSavings = (type: AccountType): boolean => type === "investment";

/** The colour to draw an account in: its own, else its type's. */
export function accountColor(account: Pick<Account, "type" | "color">): AccountColor {
  return account.color ?? ACCOUNT_TYPE_COLORS[account.type];
}

/** Cards (and loans) sit in "Cards and loans", the rest in "Money you have": by type only, never by balance. */
export function accountOwes(account: Pick<Account, "type">): boolean {
  return account.type === "credit_card";
}

/** A non-card account under zero (an overdraft): shown signed in "Money you have", with a "Below zero" line. */
export function belowZero(account: Pick<Account, "type" | "balance">): boolean {
  return !accountOwes(account) && account.balance < 0;
}

/** What a card row shows as owed, in whole rupees (paise, a multiple of 100): 0 for a card in credit or settled. */
export function cardOwedShown(balance: Paise): number {
  const owed = Math.max(0, -balance);
  return Math.floor((owed + 50) / 100) * 100;
}

type LineMember = Pick<Account, "type" | "balance"> & { id?: string; card?: Pick<AccountCard, "creditLineId"> | null };

/**
 * What each credit line holds: the sum of the balances of the cards passed for it (negative owes, positive is in
 * credit), keyed by credit line id. Owed follows the line like the limit does (ADR 0028, amendment 2026-12-14): a
 * card paid from its sibling shows no debt of its own. A card with no line is its own line (keyed by its id).
 * Callers choose which cards count: pass live cards for totals; `creditLines()` adds archived ones for "used".
 */
export function lineBalances(accounts: readonly LineMember[]): Map<string, Paise> {
  const out = new Map<string, Paise>();
  accounts.forEach((a, i) => {
    if (a.type !== "credit_card") return;
    const key = a.card?.creditLineId ?? a.id ?? `card:${i}`;
    out.set(key, (out.get(key) ?? 0) + a.balance);
  });
  return out;
}

/** The "Cards and loans" total: what each credit line shows as owed, every line counted once (a line in credit counts 0). */
export function cardsOwedTotal(accounts: readonly LineMember[]): Paise {
  let total = 0;
  for (const balance of lineBalances(accounts).values()) total += cardOwedShown(balance);
  return total;
}

/** Subtitle under the name: the type, plus the card's last digits when known. */
export function accountSubtitle(account: Pick<Account, "type" | "card" | "matchDigits">): string {
  const digits = account.card?.lastFour ?? account.matchDigits[0];
  const label = ACCOUNT_TYPE_LABELS[account.type];
  return digits ? `${label} ending ${digits}` : label;
}

/** Whether `word` is in `text` as a whole word, ignoring case: neighbours must not be letters or digits ("Axis" is not in "Taxi wallet"). */
function nameHasWord(text: string, word: string): boolean {
  const escaped = word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(?<![a-z0-9])${escaped}(?![a-z0-9])`, "i").test(text);
}

/** The grey line of an Accounts row: kind and last four ("Bank account · 6390"), the bank's short name first only when the name lacks it. Pinned by account-subtitle-golden.json (shared with Android). */
export function accountListSubtitle(account: Pick<Account, "type" | "name" | "card" | "matchDigits"> & { institution?: string | null }): string {
  const digits = account.card?.lastFour ?? account.matchDigits[0];
  const bank = institutionById(account.institution)?.short ?? null;
  const showBank = bank !== null && !nameHasWord(account.name, bank);
  return [...(showBank ? [bank] : []), ACCOUNT_TYPE_LABELS[account.type], ...(digits ? [digits] : [])].join(" · ");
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

// Kept so existing imports work; the date helpers live in dates.ts.
export { addDays, localDate } from "./dates";

/** One credit limit and the cards drawing on it. */
export type CreditLine = {
  id: string;
  limit: Paise | null;
  /** Every card on the line that is not archived, in list order. */
  cards: Account[];
  /** The line's net balance: every card's balance added up, archived included (negative owes, positive is in credit). */
  balance: Paise;
  /** What the line owes: every card's balance owed, archived cards included (the money is still owed). */
  used: Paise;
  available: Paise;
  ratio: number;
  level: CardUsage["level"];
  over: boolean;
  /** More than one card draws on this limit. */
  shared: boolean;
};

/**
 * The credit lines of a person's cards, in the order of their first card. A credit card with no card details is its own
 * line with no limit. A line with no live card is left out.
 * Used and available are worked out once per line, so two cards on one limit are not counted twice.
 */
export function creditLines(accounts: readonly Account[]): CreditLine[] {
  const byLine = new Map<string, Account[]>();
  for (const a of accounts) {
    if (a.type !== "credit_card") continue;
    // A card saved without details has no line row: it is its own line, keyed by its id (as `lineBalances` does).
    const key = a.card?.creditLineId ?? a.id;
    byLine.set(key, [...(byLine.get(key) ?? []), a]);
  }
  const lines: CreditLine[] = [];
  for (const [id, all] of byLine) {
    const cards = all.filter((a) => a.archivedAt === null);
    if (cards.length === 0) continue;
    const limit = all.find((a) => a.card?.creditLimit)?.card?.creditLimit ?? null;
    const total = all.reduce((sum, a) => sum + a.balance, 0);
    const usage = cardUsage(total, limit ?? 0);
    lines.push({ id, limit, cards, balance: total, used: usage.used, available: usage.available, ratio: usage.ratio, level: usage.level, over: limit !== null && usage.over, shared: cards.length > 1 });
  }
  return lines;
}

/**
 * The card as its row, face and status show it: on a shared line (more than one live card) the balance is the
 * line's, so a bill paid from one card does not read "in credit" there and "owed" on its sibling. Any other card is
 * returned as is. The card's own balance stays on `account` (the detail page shows it as a secondary line).
 */
export function atLineBalance<T extends { balance: Paise }>(account: T, line: Pick<CreditLine, "balance" | "shared"> | undefined): T {
  return line?.shared ? { ...account, balance: line.balance } : account;
}

/**
 * The other live credit cards a card could share its limit with (any card but itself). With `institution` (the
 * card's bank), only cards of that bank or of no known bank: the API refuses two different banks (ADR 0028).
 */
export function shareableCards(
  accounts: readonly Account[],
  selfId: string | null,
  institution?: InstitutionId | null,
): Account[] {
  return accounts.filter(
    (a) =>
      a.type === "credit_card" &&
      a.archivedAt === null &&
      a.id !== selfId &&
      (institution === undefined || sameInstitution(institution, a.institution)),
  );
}
