import type { D1Database } from "@cloudflare/workers-types";
import { newId } from "@trace/shared";
import { accountCards, accountMatchDigits, accounts, creditLines } from "@trace/db";
import {
  ACCOUNTS_MAX,
  type Account,
  type UpdateAccountInput,
  type createAccountSchema,
} from "@trace/shared/accounts";
import { and, asc, count, eq, isNull, max, sql } from "drizzle-orm";
import type { BatchItem } from "drizzle-orm/batch";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { cardValues, cardsOnLine, dropEmptyLine, lineDays, lineOfCard, setLineLimit } from "./accounts.lines";
import { toAccount, type BalanceRow } from "./accounts.utils";

// Accounts for one user. Every query is scoped by user_id; another user's
// account is simply "not found". Balances are derived, never stored (ADR 0005).

type Db = ReturnType<typeof createDb>;
type CreateInput = z.output<typeof createAccountSchema>;

export type AccountsError = "NOT_FOUND" | "LIMIT" | "ID_TAKEN" | "HAS_TRANSACTIONS" | "BAD_LINK";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: AccountsError };

/** Sum of each account's transactions: money in and out, and incoming transfers. */
function balanceRows(db: Db, userId: string) {
  return db.all<BalanceRow>(sql`
    select account_id as id,
           sum(case type when 'income' then amount else -amount end) as delta,
           count(*) as n
      from transactions
     where user_id = ${userId} and deleted_at is null
     group by account_id
    union all
    select to_account_id as id, sum(amount) as delta, count(*) as n
      from transactions
     where user_id = ${userId} and deleted_at is null and type = 'transfer'
     group by to_account_id`);
}

/** Every live account (archived ones too) with its balance: one round trip to D1. */
export async function listAccounts(d1: D1Database, userId: string): Promise<Account[]> {
  const db = createDb(d1);
  const [rows, balances, cards, digits, lines] = await Promise.all([
    db
      .select()
      .from(accounts)
      .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt)))
      .orderBy(asc(accounts.sortOrder), asc(accounts.createdAt)),
    balanceRows(db, userId),
    db.select().from(accountCards).where(eq(accountCards.userId, userId)),
    db.select().from(accountMatchDigits).where(eq(accountMatchDigits.userId, userId)),
    db.select().from(creditLines).where(eq(creditLines.userId, userId)),
  ]);
  return rows.map((row) => toAccount(row, balances, cards, digits, lines));
}

async function findAccount(d1: D1Database, userId: string, id: string): Promise<Account | null> {
  // At personal scale (ACCOUNTS_MAX) reading the list is as cheap as a
  // single-account query and keeps the balance logic in one place.
  const all = await listAccounts(d1, userId);
  return all.find((a) => a.id === id) ?? null;
}

export async function createAccount(d1: D1Database, userId: string, input: CreateInput): Promise<Result<Account>> {
  const db = createDb(d1);
  // A retried create (same id, same user) returns the account it already made.
  const existing = await db.select({ userId: accounts.userId }).from(accounts).where(eq(accounts.id, input.id)).get();
  if (existing) {
    if (existing.userId !== userId) return { ok: false, error: "ID_TAKEN" };
    const account = await findAccount(d1, userId, input.id);
    return account ? { ok: true, value: account } : { ok: false, error: "ID_TAKEN" };
  }

  const stats = await db
    .select({ n: count(), last: max(accounts.sortOrder) })
    .from(accounts)
    .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt)))
    .get();
  if ((stats?.n ?? 0) >= ACCOUNTS_MAX) return { ok: false, error: "LIMIT" };

  const card = input.type === "credit_card" ? input.card : null;
  const digits = [...new Set(input.matchDigits)];
  // The card's line: the one another of this person's cards is on, or a new one holding this card's limit.
  let lineId = "";
  if (card) {
    if (card.shareLimitWith) {
      const shared = await lineOfCard(db, userId, card.shareLimitWith);
      if (!shared) return { ok: false, error: "BAD_LINK" };
      lineId = shared;
    } else {
      lineId = newId();
    }
  }
  const newLine = card && !card.shareLimitWith;
  await db.batch([
    db.insert(accounts).values({
      id: input.id,
      userId,
      name: input.name,
      type: input.type,
      openingBalance: input.openingBalance,
      color: input.color,
      sortOrder: (stats?.last ?? -1) + 1,
    }),
    ...(card && newLine ? [db.insert(creditLines).values({ id: lineId, userId, creditLimit: card.creditLimit })] : []),
    // Joining a line with a limit typed (not left empty) sets that line's limit: it is one limit for every card on it.
    ...(card && !newLine && card.creditLimit !== null ? [setLineLimit(db, userId, lineId, card.creditLimit)] : []),
    ...(card ? lineDays(db, userId, lineId, card) : []),
    ...(card ? [db.insert(accountCards).values(cardValues(input.id, userId, lineId, card))] : []),
    ...(digits.length
      ? [db.insert(accountMatchDigits).values(digits.map((d) => ({ accountId: input.id, userId, digits: d })))]
      : []),
  ]);
  const account = await findAccount(d1, userId, input.id);
  return account ? { ok: true, value: account, created: true } : { ok: false, error: "NOT_FOUND" };
}

export async function updateAccount(
  d1: D1Database,
  userId: string,
  id: string,
  input: UpdateAccountInput,
): Promise<Result<Account>> {
  const current = await findAccount(d1, userId, id);
  if (!current) return { ok: false, error: "NOT_FOUND" };
  const db = createDb(d1);

  const fields: Partial<typeof accounts.$inferInsert> = { updatedAt: Date.now() };
  if (input.name !== undefined) fields.name = input.name;
  if (input.openingBalance !== undefined) fields.openingBalance = input.openingBalance;
  if (input.color !== undefined) fields.color = input.color;
  if (input.archived !== undefined) {
    fields.archivedAt = input.archived ? (current.archivedAt ?? Date.now()) : null;
  }

  const scoped = and(eq(accounts.id, id), eq(accounts.userId, userId));
  const ownedCard = and(eq(accountCards.accountId, id), eq(accountCards.userId, userId));
  const ownedDigits = and(eq(accountMatchDigits.accountId, id), eq(accountMatchDigits.userId, userId));
  const digits = input.matchDigits ? [...new Set(input.matchDigits)] : null;
  const card = current.type === "credit_card" ? input.card : undefined;
  const oldLine = current.card?.creditLineId;

  // Which line the card ends up on: another card's line, its own line when it shares with nobody (a new one
  // when it leaves a shared line), and what happens to the line's limit.
  let lineId = oldLine ?? "";
  let lineWrites: BatchItem<"sqlite">[] = [];
  if (card) {
    if (card.shareLimitWith) {
      const target = card.shareLimitWith === id ? null : await lineOfCard(db, userId, card.shareLimitWith);
      if (!target) return { ok: false, error: "BAD_LINK" };
      lineId = target;
      // On the line it already shares, the limit typed here edits it for every card (empty clears it); joining another
      // line sets that line's limit only when one was typed.
      if (target === oldLine || card.creditLimit !== null) lineWrites = [setLineLimit(db, userId, target, card.creditLimit)];
    } else if (oldLine && (await cardsOnLine(db, userId, oldLine)) <= 1) {
      // No other live card on the line (a closed card does not count): the limit is this card's, edit it in place.
      lineWrites = [setLineLimit(db, userId, oldLine, card.creditLimit)];
    } else {
      lineId = newId();
      lineWrites = [db.insert(creditLines).values({ id: lineId, userId, creditLimit: card.creditLimit })];
    }
  }

  await db.batch([
    db.update(accounts).set(fields).where(scoped),
    ...lineWrites,
    ...(card ? lineDays(db, userId, lineId, card, true) : []),
    ...(card === null ? [db.delete(accountCards).where(ownedCard)] : []),
    ...(card
      ? [
          db
            .insert(accountCards)
            .values(cardValues(id, userId, lineId, card))
            .onConflictDoUpdate({ target: accountCards.accountId, set: { ...cardValues(id, userId, lineId, card), updatedAt: Date.now() } }),
        ]
      : []),
    ...(oldLine && (card === null || (card && lineId !== oldLine)) ? [dropEmptyLine(db, userId, oldLine)] : []),
    ...(digits ? [db.delete(accountMatchDigits).where(ownedDigits)] : []),
    ...(digits?.length
      ? [db.insert(accountMatchDigits).values(digits.map((d) => ({ accountId: id, userId, digits: d })))]
      : []),
  ]);
  const account = await findAccount(d1, userId, id);
  return account ? { ok: true, value: account } : { ok: false, error: "NOT_FOUND" };
}

/** Only an account no transaction uses can be deleted; others are archived instead. */
export async function deleteAccount(d1: D1Database, userId: string, id: string): Promise<Result<null>> {
  const current = await findAccount(d1, userId, id);
  if (!current) return { ok: false, error: "NOT_FOUND" };
  const db = createDb(d1);
  // Soft-deleted transactions still point at the account, so count them too.
  const used = await db.get<{ n: number }>(sql`
    select count(*) as n from transactions
     where user_id = ${userId} and (account_id = ${id} or to_account_id = ${id})`);
  if ((used?.n ?? 0) > 0) return { ok: false, error: "HAS_TRANSACTIONS" };
  await db.batch([
    db
      .update(accounts)
      .set({ deletedAt: Date.now(), updatedAt: Date.now() })
      .where(and(eq(accounts.id, id), eq(accounts.userId, userId))),
    db.delete(accountCards).where(and(eq(accountCards.accountId, id), eq(accountCards.userId, userId))),
    ...(current.card ? [dropEmptyLine(db, userId, current.card.creditLineId)] : []),
    db.delete(accountMatchDigits).where(and(eq(accountMatchDigits.accountId, id), eq(accountMatchDigits.userId, userId))),
  ]);
  return { ok: true, value: null };
}

/** Saves the order the person dragged the accounts into. Unknown ids are ignored. */
export async function reorderAccounts(d1: D1Database, userId: string, ids: string[]): Promise<void> {
  const db = createDb(d1);
  const [first, ...rest] = ids.map((id, index) =>
    db
      .update(accounts)
      .set({ sortOrder: index, updatedAt: Date.now() })
      .where(and(eq(accounts.id, id), eq(accounts.userId, userId), isNull(accounts.deletedAt))),
  );
  if (first) await db.batch([first, ...rest]);
}

/**
 * Net change to net worth per day after `from` (exclusive), counting only live
 * accounts that aren't archived; transfers between two of them cancel out.
 * Clients build the trend backwards from today's total (netWorthSeries).
 */
export async function netWorthDeltas(d1: D1Database, userId: string, from: string | undefined) {
  const db = createDb(d1);
  const since = from ? sql`and t.local_date > ${from}` : sql``;
  const [deltas, first] = await Promise.all([
    db.all<{ date: string; delta: number }>(sql`
      select t.local_date as date,
             sum(case when a.id is not null then (case t.type when 'income' then t.amount else -t.amount end) else 0 end
               + case when t.type = 'transfer' and b.id is not null then t.amount else 0 end) as delta
        from transactions t
        left join accounts a on a.id = t.account_id and a.user_id = t.user_id
             and a.deleted_at is null and a.archived_at is null
        left join accounts b on b.id = t.to_account_id and b.user_id = t.user_id
             and b.deleted_at is null and b.archived_at is null
       where t.user_id = ${userId} and t.deleted_at is null ${since}
       group by t.local_date
      having delta <> 0
       order by t.local_date`),
    db.get<{ date: string | null }>(sql`
      select min(local_date) as date from transactions where user_id = ${userId} and deleted_at is null`),
  ]);
  return { deltas, firstDate: first?.date ?? null };
}
