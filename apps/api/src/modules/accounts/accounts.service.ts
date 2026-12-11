import type { D1Database } from "@cloudflare/workers-types";
import { newId } from "@trace/shared";
import { accountBalances, accountCards, accountMatchDigits, accounts, creditLines, recurringSeries, transactions } from "@trace/db";
import { ACCOUNTS_MAX, type Account, type UpdateAccountInput, type createAccountSchema, defaultCountsAsSavings } from "@trace/shared/accounts";
import { sameInstitution } from "@trace/shared/institutions";
import { and, asc, count, eq, getTableColumns, isNotNull, isNull, max, or, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, alreadyApplied, isGuardMissed, isUniqueError } from "../../lib/saves";
import { bankClash, cardValues, dropEmptyLine, lineDays, lineForEdit, lineOfCard, setLineLimit } from "./accounts.lines";
import { toAccount } from "./accounts.utils";

// Accounts for one user. Every query is scoped by user_id; another user's
// account is simply "not found". The balance is the opening balance plus the
// account's transactions (ADR 0005), read from the account_balances rollup that
// triggers keep in step with every transaction write (ADR 0033).

type CreateInput = z.output<typeof createAccountSchema>;

export type AccountsError = "NOT_FOUND" | "LIMIT" | "ID_TAKEN" | "HAS_TRANSACTIONS" | "BAD_LINK" | "BANK_MISMATCH" | "CONFLICT" | "SAVINGS_TYPE";
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: AccountsError; current?: Account };

const balanceColumns = { id: accountBalances.accountId, delta: accountBalances.delta, n: accountBalances.n };

/** Every live account (archived ones too) with its balance: one round trip, one row read per account (no transaction scan). */
export async function listAccounts(d1: D1Database, userId: string): Promise<Account[]> {
  const db = createDb(d1);
  const [rows, balances, cards, digits, lines] = await db.batch([
    db
      .select()
      .from(accounts)
      .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt)))
      .orderBy(asc(accounts.sortOrder), asc(accounts.createdAt)),
    db.select(balanceColumns).from(accountBalances).where(eq(accountBalances.userId, userId)),
    db.select().from(accountCards).where(eq(accountCards.userId, userId)),
    db.select().from(accountMatchDigits).where(eq(accountMatchDigits.userId, userId)),
    db.select().from(creditLines).where(eq(creditLines.userId, userId)),
  ]);
  return rows.map((row) => toAccount(row, balances, cards, digits, lines));
}

/** One live account with its balance, card, line and digits: one round trip, a handful of rows by key. */
export async function findAccount(d1: D1Database, userId: string, id: string): Promise<Account | null> {
  const db = createDb(d1);
  const [rows, balances, cards, digits, lines] = await db.batch([
    db
      .select()
      .from(accounts)
      .where(and(eq(accounts.id, id), eq(accounts.userId, userId), isNull(accounts.deletedAt))),
    db.select(balanceColumns).from(accountBalances).where(and(eq(accountBalances.accountId, id), eq(accountBalances.userId, userId))),
    db.select().from(accountCards).where(and(eq(accountCards.accountId, id), eq(accountCards.userId, userId))),
    db.select().from(accountMatchDigits).where(and(eq(accountMatchDigits.accountId, id), eq(accountMatchDigits.userId, userId))),
    db
      .select(getTableColumns(creditLines))
      .from(creditLines)
      .innerJoin(accountCards, eq(accountCards.creditLineId, creditLines.id))
      .where(and(eq(accountCards.accountId, id), eq(creditLines.userId, userId))),
  ]);
  const row = rows[0];
  return row ? toAccount(row, balances, cards, digits, lines) : null;
}

/** Whether this person has an account with this id that was deleted (a repeated delete). */
async function wasDeleted(d1: D1Database, userId: string, id: string): Promise<boolean> {
  const where = and(eq(accounts.id, id), eq(accounts.userId, userId), isNotNull(accounts.deletedAt));
  return !!(await createDb(d1).select({ id: accounts.id }).from(accounts).where(where).get());
}

/** A create whose id is already used: yours comes back (a retry), anyone else's is refused. */
async function existingById(d1: D1Database, userId: string, id: string): Promise<Result<Account> | null> {
  const existing = await createDb(d1).select({ userId: accounts.userId }).from(accounts).where(eq(accounts.id, id)).get();
  if (!existing) return null;
  if (existing.userId !== userId) return { ok: false, error: "ID_TAKEN" };
  const account = await findAccount(d1, userId, id);
  return account ? { ok: true, value: account } : { ok: false, error: "ID_TAKEN" };
}

export async function createAccount(d1: D1Database, userId: string, input: CreateInput): Promise<Result<Account>> {
  const db = createDb(d1);
  // A retried create (same id, same user) returns the account it already made.
  const known = await existingById(d1, userId, input.id);
  if (known) return known;
  // A credit card never counts as savings (ADR 0036): money paid to it is a card bill.
  if (input.countsAsSavings && input.type === "credit_card") return { ok: false, error: "SAVINGS_TYPE" };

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
      // A limit is shared only within one bank (ADR 0028 amendment); a card of no known bank (old data) may still join.
      if (!sameInstitution(input.institution, shared.institution) || (await bankClash(db, userId, shared.lineId, input.id, input.institution))) {
        return { ok: false, error: "BANK_MISMATCH" };
      }
      lineId = shared.lineId;
    } else {
      lineId = newId();
    }
  }
  const newLine = card && !card.shareLimitWith;
  try {
    await db.batch([
    db.insert(accounts).values({
      id: input.id,
      userId,
      name: input.name,
      type: input.type,
      openingBalance: input.openingBalance,
      color: input.color,
      institution: input.institution,
      countsAsSavings: input.countsAsSavings ?? defaultCountsAsSavings(input.type),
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
  } catch (e) {
    // Two tries of the same save raced past the check above (ADR 0032); the batch is all or nothing, so the other made it.
    if (isUniqueError(e)) {
      const raced = await existingById(d1, userId, input.id);
      if (raced) return raced;
    }
    throw e;
  }
  const account = await findAccount(d1, userId, input.id);
  return account ? { ok: true, value: account, created: true } : { ok: false, error: "NOT_FOUND" };
}

export async function updateAccount(d1: D1Database, userId: string, id: string, input: UpdateAccountInput, base?: number): Promise<Result<Account>> {
  const current = await findAccount(d1, userId, id);
  if (!current) return { ok: false, error: "NOT_FOUND" };
  // Edited from an older copy (ADR 0032): a conflict, unless the account already holds this edit (a retry).
  if (base !== undefined && current.updatedAt !== base) return staleOrSame(input, current);
  if (input.countsAsSavings && current.type === "credit_card") return { ok: false, error: "SAVINGS_TYPE" };
  const db = createDb(d1);

  const fields: Partial<typeof accounts.$inferInsert> = { updatedAt: Date.now() };
  if (input.name !== undefined) fields.name = input.name;
  if (input.openingBalance !== undefined) fields.openingBalance = input.openingBalance;
  if (input.color !== undefined) fields.color = input.color;
  if (input.institution !== undefined) fields.institution = input.institution;
  if (input.countsAsSavings !== undefined) fields.countsAsSavings = input.countsAsSavings;
  if (input.archived !== undefined) {
    fields.archivedAt = input.archived ? (current.archivedAt ?? Date.now()) : null;
  }

  const scoped = and(eq(accounts.id, id), eq(accounts.userId, userId));
  const ownedCard = and(eq(accountCards.accountId, id), eq(accountCards.userId, userId));
  const ownedDigits = and(eq(accountMatchDigits.accountId, id), eq(accountMatchDigits.userId, userId));
  const digits = input.matchDigits ? [...new Set(input.matchDigits)] : null;
  const card = current.type === "credit_card" ? input.card : undefined;
  const oldLine = current.card?.creditLineId;
  // The bank after this edit, and whether this edit changes it (ADR 0028 amendment: one bank per shared limit).
  const institution = input.institution !== undefined ? input.institution : (current.institution ?? null);
  const bankChanged = input.institution !== undefined && input.institution !== (current.institution ?? null);

  const plan = await lineForEdit(db, userId, id, oldLine, card, institution, bankChanged);
  if (!plan.ok) return plan;
  const { lineId, writes: lineWrites } = plan;

  // The account's UPDATE goes first and holds the check (ADR 0032): still live and, with a base, still at that
  // updatedAt. If it matched nothing, GUARD_MISSED fails the batch, so no card, line or digits write applies either.
  const guard = and(scoped, isNull(accounts.deletedAt), base === undefined ? undefined : eq(accounts.updatedAt, base));
  try {
    await db.batch([
    db.update(accounts).set(fields).where(guard),
    db.run(GUARD_MISSED),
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
    ...(digits?.length ? [db.insert(accountMatchDigits).values(digits.map((d) => ({ accountId: id, userId, digits: d })))] : []),
    // Restoring an archived account lets the cron post its blocked series again (ADR 0029).
    ...(input.archived === false
      ? [
          db
            .update(recurringSeries)
            .set({ blockedReason: null })
            .where(
              and(
                eq(recurringSeries.userId, userId),
                eq(recurringSeries.blockedReason, "account"),
                or(eq(recurringSeries.accountId, id), eq(recurringSeries.toAccountId, id)),
              ),
            ),
        ]
      : []),
    ]);
  } catch (e) {
    if (!isGuardMissed(e)) throw e;
    // Changed or deleted between the read and the write.
    const now = await findAccount(d1, userId, id);
    return now && base !== undefined ? staleOrSame(input, now) : { ok: false, error: "NOT_FOUND" };
  }
  const account = await findAccount(d1, userId, id);
  return account ? { ok: true, value: account } : { ok: false, error: "NOT_FOUND" };
}

/** A based edit on a changed account: a CONFLICT, unless the account already holds this edit (a retry). */
function staleOrSame(input: UpdateAccountInput, current: Account): Result<Account> {
  return alreadyApplied(input, { ...current, archived: current.archivedAt !== null })
    ? { ok: true, value: current }
    : { ok: false, error: "CONFLICT", current };
}

/** Only an account no transaction uses can be deleted; others are archived instead. Deleting it again is a success (ADR 0032). */
/**
 * Deletes an account no live transaction uses: exactly `hasTransactions` (the rollup counts live rows, incoming
 * transfers too), so a client showing Delete only when it is false is never refused. Its own deleted expenses and
 * income (the Undo trash) go for good in the same batch; deleted transfers stay, and can't be restored onto it.
 * The UPDATE holds the check, then GUARD_MISSED: a transaction added between the read and the write stops it all.
 */
export async function deleteAccount(d1: D1Database, userId: string, id: string): Promise<Result<null>> {
  const current = await findAccount(d1, userId, id);
  if (!current) return (await wasDeleted(d1, userId, id)) ? { ok: true, value: null } : { ok: false, error: "NOT_FOUND" };
  if (current.hasTransactions) return { ok: false, error: "HAS_TRANSACTIONS" };
  const db = createDb(d1);
  const unused = sql`coalesce((select ${accountBalances.n} from ${accountBalances} where ${accountBalances.accountId} = ${id}), 0) = 0`;
  try {
    await db.batch([
      db.update(accounts).set({ deletedAt: Date.now(), updatedAt: Date.now() }).where(and(eq(accounts.id, id), eq(accounts.userId, userId), isNull(accounts.deletedAt), unused)),
      db.run(GUARD_MISSED),
      // Only its own trash: a deleted transfer to or from another account stays (that account's history; restoring it
      // onto this deleted account is refused by deleteTransaction).
      db.delete(transactions).where(and(eq(transactions.userId, userId), isNotNull(transactions.deletedAt), eq(transactions.accountId, id), isNull(transactions.toAccountId))),
      db.delete(accountCards).where(and(eq(accountCards.accountId, id), eq(accountCards.userId, userId))),
      ...(current.card ? [dropEmptyLine(db, userId, current.card.creditLineId)] : []),
      db.delete(accountMatchDigits).where(and(eq(accountMatchDigits.accountId, id), eq(accountMatchDigits.userId, userId))),
    ] as unknown as Parameters<typeof db.batch>[0]);
  } catch (error) {
    if (!isGuardMissed(error)) throw error;
    // A transaction landed on it, or another request deleted it, since the read: nothing was written.
    if (await wasDeleted(d1, userId, id)) return { ok: true, value: null };
    return (await findAccount(d1, userId, id)) ? { ok: false, error: "HAS_TRANSACTIONS" } : { ok: false, error: "NOT_FOUND" };
  }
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
