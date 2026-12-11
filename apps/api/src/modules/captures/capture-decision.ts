import { accountCards, accountMatchDigits, accounts, type captures, categories, categoryRules, type transactions } from "@trace/db";
import { type CaptureChannel, type CaptureParsed, type CaptureReason, captureDecision } from "@trace/shared/captures";
import { and, eq, isNull } from "drizzle-orm";
import type { createDb } from "../../lib/db";
import { matchAccount, matchRule } from "./captures.utils";

// The server's decision for one parsed message (ADR 0025), shared by capture sync and re-read (ADR 0027
// amendment) so both book or queue a message by exactly the same rules.

export type Db = ReturnType<typeof createDb>;

/** Your live, unarchived accounts with their bank-message digits and card last 4: the reads account matching needs. */
export function digitsReads(db: Db, userId: string) {
  return [
    db
      .select({ id: accounts.id, type: accounts.type })
      .from(accounts)
      .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt), isNull(accounts.archivedAt))),
    db.select().from(accountMatchDigits).where(eq(accountMatchDigits.userId, userId)),
    db.select({ accountId: accountCards.accountId, lastFour: accountCards.lastFour }).from(accountCards).where(eq(accountCards.userId, userId)),
  ] as const;
}

/** The reads that decide a capture for you (accounts and their digits, rules, categories), sent inside a caller's batch. */
export function decisionReads(db: Db, userId: string) {
  return [
    ...digitsReads(db, userId),
    db.select({ match: categoryRules.match, categoryId: categoryRules.categoryId }).from(categoryRules).where(eq(categoryRules.userId, userId)),
    db
      .select({ id: categories.id, kind: categories.kind, name: categories.name })
      .from(categories)
      .where(and(eq(categories.userId, userId), isNull(categories.deletedAt), isNull(categories.archivedAt))),
  ] as const;
}

type Results<T extends readonly unknown[]> = { -readonly [K in keyof T]: Awaited<T[K]> };
type DecisionRows = Results<ReturnType<typeof decisionReads>>;
type DigitsRows = Results<ReturnType<typeof digitsReads>>;

/** Each account with every set of digits that points at it (saved digits and the card's last 4). */
export function digitsAccounts([live, digits, cards]: DigitsRows) {
  return live.map((a) => ({
    ...a,
    digits: [...digits.filter((d) => d.accountId === a.id).map((d) => d.digits), ...cards.filter((c) => c.accountId === a.id && c.lastFour).map((c) => c.lastFour!)],
  }));
}

export function decisionContext([live, digits, cards, rules, cats]: DecisionRows) {
  const withDigits = digitsAccounts([live, digits, cards]);
  const fallback = (kind: "expense" | "income") =>
    cats.find((c) => c.kind === kind && c.name === (kind === "expense" ? "Other" : "Other income"))?.id ?? cats.find((c) => c.kind === kind)?.id ?? null;
  return { accounts: withDigits, rules, fallback, cashAccounts: live.filter((a) => a.type === "cash") };
}
export type DecisionContext = ReturnType<typeof decisionContext>;

/**
 * What the server does with one parsed message (ADR 0025), shared by sync and re-read: make the transaction
 * when the read is confident, one account matches its digits and a category (or the cash account) is found;
 * otherwise it waits in Review with a reason.
 */
export function decide(ctx: DecisionContext, p: CaptureParsed) {
  const decision = captureDecision(p);
  const accountId = matchAccount(ctx.accounts, p.last4);
  // A cash withdrawal moves money to your one cash account (old ingest).
  const cash = p.atm && p.type === "expense" && ctx.cashAccounts.length === 1 && ctx.cashAccounts[0]!.id !== accountId ? ctx.cashAccounts[0]!.id : null;
  const categoryId = cash || !p.type ? null : (matchRule(ctx.rules, p.merchant) ?? ctx.fallback(p.type));
  const create = decision.create && !!accountId && (!!cash || !!categoryId) && !!p.type && !!p.amount;
  const reason: CaptureReason = decision.reason ?? (accountId ? "low_confidence" : "no_matching_account");
  return { create, reason, accountId, cash, categoryId };
}

/** The transaction a decided capture makes. */
export function transactionRow(
  userId: string,
  id: string,
  capture: { id: string; channel: CaptureChannel; receivedAt: number; localDate: string },
  p: CaptureParsed,
  d: ReturnType<typeof decide>,
): typeof transactions.$inferInsert {
  return {
    id,
    userId,
    type: d.cash ? "transfer" : p.type!,
    amount: p.amount!,
    accountId: d.accountId!,
    toAccountId: d.cash,
    categoryId: d.categoryId,
    occurredAt: p.occurredAt ?? capture.receivedAt,
    localDate: capture.localDate,
    payee: p.merchant,
    source: capture.channel,
    reviewStatus: "unreviewed",
    captureId: capture.id,
  };
}

/** The parsed columns of a capture, from one read. */
export function parsedColumns(p: CaptureParsed, parserVersion: number) {
  return {
    parserId: p.parserId,
    parserVersion,
    confidence: p.confidence,
    type: p.type,
    amount: p.amount,
    currency: p.currency,
    last4: p.last4,
    instrument: p.instrument,
    merchant: p.merchant,
    ref: p.ref,
    bankName: p.bankName,
    balance: p.balance,
  };
}

/**
 * A re-read laid over the stored read (ADR 0027 amendment): each parsed field takes the new value when the
 * new read found one, else keeps the stored value, so a better read never wipes what the old one found.
 */
export function mergeRead(stored: typeof captures.$inferSelect, p: CaptureParsed): CaptureParsed {
  return {
    ...p,
    type: p.type ?? stored.type,
    amount: p.amount ?? stored.amount,
    currency: p.currency ?? stored.currency,
    last4: p.last4 ?? stored.last4,
    instrument: p.instrument ?? stored.instrument,
    merchant: p.merchant ?? stored.merchant,
    ref: p.ref ?? stored.ref,
    bankName: p.bankName ?? stored.bankName,
    balance: p.balance ?? stored.balance,
  };
}
