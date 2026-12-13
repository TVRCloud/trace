import type { D1Database } from "@cloudflare/workers-types";
import { accountBalances, accountCards, accountMatchDigits, accounts, creditLines } from "@trace/db";
import type { Account } from "@trace/shared/accounts";
import { and, asc, eq, getTableColumns, isNull, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { toAccount } from "./accounts.utils";

// The read side of accounts: lists, one account, and the net worth deltas. Every query is scoped by user_id.
// The balance is the opening balance plus the account's transactions (ADR 0005), read from the account_balances
// rollup that triggers keep in step with every transaction write (ADR 0033).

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
