import type { D1Database } from "@cloudflare/workers-types";
import { accounts, categories, transactions } from "@trace/db";
import { type ListTransactionsQuery, type Transaction, type TransactionPage, type UpdateTransactionInput, decodeCursor, encodeCursor, shapeIssues } from "@trace/shared/transactions";
import type { createTransactionSchema } from "@trace/shared/transactions-schemas";
import { listTransactionsSchema } from "@trace/shared/transactions-schemas";
import { type AnyColumn, type SQL, and, desc, eq, gte, inArray, isNull, lt, lte, or, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { alreadyApplied, isUniqueError } from "../../lib/saves";

// Transactions (issue #20). Scoped by user. Balances are derived from these
// rows (ADR 0005), so editing any field is safe. Deletes are soft, so Undo
// restores the row.

type Row = typeof transactions.$inferSelect;
type CreateInput = z.output<typeof createTransactionSchema>;
type Issue = { path: string; message: string };

export type TxError =
  | { kind: "NOT_FOUND" }
  | { kind: "ID_TAKEN" }
  | { kind: "INVALID"; issues: Issue[] }
  | { kind: "CONFLICT"; current: Transaction };
export type Result<T> = { ok: true; value: T; created?: boolean } | { ok: false; error: TxError };

export function toTransaction(row: Row): Transaction {
  return {
    id: row.id,
    type: row.type,
    amount: row.amount,
    accountId: row.accountId,
    toAccountId: row.toAccountId ?? null,
    categoryId: row.categoryId ?? null,
    occurredAt: row.occurredAt,
    localDate: row.localDate,
    payee: row.payee ?? null,
    note: row.note ?? null,
    source: row.source,
    reviewStatus: row.reviewStatus ?? null,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  };
}

/** Escapes LIKE wildcards in a search term (used with ESCAPE '\\'). */
export function likeTerm(q: string): string {
  return `%${q.replace(/[\\%_]/g, (m) => `\\${m}`)}%`;
}

const contains = (column: AnyColumn, q: string) => sql`${column} like ${likeTerm(q)} escape '\\'`;

/**
 * Checks the accounts and category belong to you and fit the type: new
 * money can't go to an archived account, and a category's kind must match
 * (an expense category for spending). Returns field issues.
 */
export async function checkRefs(d1: D1Database, userId: string, t: Pick<Row, "type" | "accountId" | "toAccountId" | "categoryId">, isNew: boolean): Promise<Issue[]> {
  const issues: Issue[] = shapeIssues({ type: t.type, accountId: t.accountId, toAccountId: t.toAccountId ?? null, categoryId: t.categoryId ?? null });
  if (issues.length) return issues;
  const db = createDb(d1);
  const ids = [t.accountId, ...(t.toAccountId ? [t.toAccountId] : [])];
  const [owned, category] = await db.batch([
    db
      .select({ id: accounts.id, archivedAt: accounts.archivedAt })
      .from(accounts)
      .where(and(eq(accounts.userId, userId), isNull(accounts.deletedAt), inArray(accounts.id, ids))),
    db
      .select({ kind: categories.kind })
      .from(categories)
      .where(and(eq(categories.userId, userId), isNull(categories.deletedAt), eq(categories.id, t.categoryId ?? ""))),
  ]);
  const byId = new Map(owned.map((a) => [a.id, a]));
  for (const [path, id] of [["accountId", t.accountId], ["toAccountId", t.toAccountId]] as const) {
    if (!id) continue;
    const account = byId.get(id);
    if (!account) issues.push({ path, message: "That account doesn't exist." });
    else if (isNew && account.archivedAt !== null) issues.push({ path, message: "That account is archived. Restore it first, or pick another." });
  }
  if (t.type !== "transfer") {
    const kind = category[0]?.kind;
    if (!kind) issues.push({ path: "categoryId", message: "That category doesn't exist." });
    else if (kind !== t.type) issues.push({ path: "categoryId", message: t.type === "expense" ? "Pick a spending category." : "Pick an income category." });
  }
  return issues;
}

async function findRow(d1: D1Database, userId: string, id: string, includeDeleted = false) {
  return createDb(d1)
    .select()
    .from(transactions)
    .where(and(eq(transactions.id, id), eq(transactions.userId, userId), includeDeleted ? undefined : isNull(transactions.deletedAt)))
    .get();
}

/** A create whose id is already used: yours comes back as it is (a retry), anyone else's is refused. */
async function existingById(d1: D1Database, userId: string, id: string): Promise<Result<Transaction> | null> {
  const existing = await createDb(d1).select().from(transactions).where(eq(transactions.id, id)).get();
  if (!existing) return null;
  return existing.userId === userId ? { ok: true, value: toTransaction(existing) } : { ok: false, error: { kind: "ID_TAKEN" } };
}

export async function createTransaction(d1: D1Database, userId: string, input: CreateInput): Promise<Result<Transaction>> {
  const known = await existingById(d1, userId, input.id);
  if (known) return known;
  const issues = await checkRefs(d1, userId, input, true);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  try {
    const [row] = await createDb(d1).insert(transactions).values({ ...input, userId }).returning();
    return { ok: true, value: toTransaction(row!), created: true };
  } catch (e) {
    // Two tries of the same save raced past the check above (ADR 0032): the other one made the row.
    if (isUniqueError(e)) {
      const raced = await existingById(d1, userId, input.id);
      if (raced) return raced;
    }
    throw e;
  }
}

/**
 * Edits any field. With `base` (the updatedAt the edit started from) a row
 * changed since is a CONFLICT carrying the row as it is now, unless it already
 * holds this edit (a retry whose first try landed). The check is part of the
 * UPDATE, so two devices cannot both pass it.
 */
export async function updateTransaction(
  d1: D1Database,
  userId: string,
  id: string,
  input: UpdateTransactionInput,
  base?: number,
): Promise<Result<Transaction>> {
  const current = await findRow(d1, userId, id);
  if (!current) return { ok: false, error: { kind: "NOT_FOUND" } };
  if (base !== undefined && current.updatedAt !== base) return staleOrSame(current, input);
  const merged = { ...current, ...input };
  // Switching to or from a transfer clears what the new type doesn't use.
  if (merged.type === "transfer") merged.categoryId = null;
  else merged.toAccountId = null;
  const issues = await checkRefs(d1, userId, merged, input.accountId !== undefined || input.toAccountId !== undefined);
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  // Only the fields this edit sends (and what a type switch clears), so a field changed meanwhile on another device
  // is not written back from the copy read above.
  const fields: Partial<typeof transactions.$inferInsert> = { ...input, updatedAt: Date.now() };
  if (merged.type === "transfer" && (input.type !== undefined || input.categoryId !== undefined)) fields.categoryId = null;
  if (merged.type !== "transfer" && (input.type !== undefined || input.toAccountId !== undefined)) fields.toAccountId = null;
  const [row] = await createDb(d1)
    .update(transactions)
    .set(fields)
    .where(
      and(
        eq(transactions.id, id),
        eq(transactions.userId, userId),
        isNull(transactions.deletedAt),
        base === undefined ? undefined : eq(transactions.updatedAt, base),
      ),
    )
    .returning();
  if (row) return { ok: true, value: toTransaction(row) };
  // Changed (or deleted) between the read and the write.
  const now = await findRow(d1, userId, id);
  return now ? staleOrSame(now, input) : { ok: false, error: { kind: "NOT_FOUND" } };
}

function staleOrSame(row: Row, input: UpdateTransactionInput): Result<Transaction> {
  const current = toTransaction(row);
  return alreadyApplied(input, current) ? { ok: true, value: current } : { ok: false, error: { kind: "CONFLICT", current } };
}

/** Both of a transaction's accounts still exist (not deleted): checked inside a restore's UPDATE. */
const accountsLive = sql`exists (select 1 from ${accounts} where ${accounts.id} = ${transactions.accountId} and ${accounts.deletedAt} is null)
  and (${transactions.toAccountId} is null or exists (select 1 from ${accounts} where ${accounts.id} = ${transactions.toAccountId} and ${accounts.deletedAt} is null))`;

/**
 * Soft delete (Undo restores it). Both are safe to repeat (ADR 0032): deleting
 * a deleted row, or restoring a live one, returns it unchanged. Another
 * person's row is NOT_FOUND, and so is a restore onto a deleted account.
 */
export async function deleteTransaction(d1: D1Database, userId: string, id: string, restore = false): Promise<Result<Transaction>> {
  const current = await findRow(d1, userId, id, true);
  if (!current) return { ok: false, error: { kind: "NOT_FOUND" } };
  if ((current.deletedAt !== null) !== restore) return { ok: true, value: toTransaction(current) };
  const [row] = await createDb(d1)
    .update(transactions)
    .set({ deletedAt: restore ? null : Date.now(), updatedAt: Date.now() })
    .where(and(eq(transactions.id, id), eq(transactions.userId, userId), restore ? accountsLive : undefined))
    .returning();
  // A restore whose account (or a transfer's other account) was deleted meanwhile: it can't come back (ADR 0024).
  return row ? { ok: true, value: toTransaction(row) } : { ok: false, error: { kind: "NOT_FOUND" } };
}

export async function getTransaction(d1: D1Database, userId: string, id: string): Promise<Transaction | null> {
  const row = await findRow(d1, userId, id);
  return row ? toTransaction(row) : null;
}

/** One page, newest first, by keyset (no OFFSET, no total count). An account filter includes money moved into it. */
export async function listTransactions(d1: D1Database, userId: string, query: ListTransactionsQuery): Promise<TransactionPage> {
  const q = listTransactionsSchema.parse(query);
  const where: (SQL | undefined)[] = [eq(transactions.userId, userId), isNull(transactions.deletedAt)];
  if (q.from) where.push(gte(transactions.localDate, q.from));
  if (q.to) where.push(lte(transactions.localDate, q.to));
  if (q.type) where.push(eq(transactions.type, q.type));
  if (q.categoryId) where.push(eq(transactions.categoryId, q.categoryId));
  if (q.accountId) where.push(or(eq(transactions.accountId, q.accountId), eq(transactions.toAccountId, q.accountId)));
  if (q.q) where.push(or(contains(transactions.payee, q.q), contains(transactions.note, q.q)));
  const cursor = q.cursor ? decodeCursor(q.cursor) : null;
  if (cursor) {
    where.push(
      or(
        lt(transactions.localDate, cursor.localDate),
        and(eq(transactions.localDate, cursor.localDate), lt(transactions.occurredAt, cursor.occurredAt)),
        and(eq(transactions.localDate, cursor.localDate), eq(transactions.occurredAt, cursor.occurredAt), lt(transactions.id, cursor.id)),
      ),
    );
  }
  const rows = await createDb(d1)
    .select()
    .from(transactions)
    .where(and(...where))
    .orderBy(desc(transactions.localDate), desc(transactions.occurredAt), desc(transactions.id))
    .limit(q.limit + 1);
  const items = rows.slice(0, q.limit).map(toTransaction);
  const last = items.at(-1);
  return { items, nextCursor: rows.length > q.limit && last ? encodeCursor(last) : null };
}

