import type { D1Database } from "@cloudflare/workers-types";
import { accountMatchDigits, captures, categoryRules, transactions } from "@trace/db";
import { type ReviewInbox, type resolveCaptureSchema, merchantKey } from "@trace/shared/captures";
import { and, count, desc, eq, inArray, isNull } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { toCapture } from "../captures/captures.service";
import { createTransaction, toTransaction } from "../transactions/transactions.service";

// Review (ADR 0025): confirm captured payments, and resolve the ones that
// couldn't be matched. Corrections are ordinary transaction edits; "Not mine"
// and "Mark duplicate" are deletes.

const LIMIT = 100;

const unreviewed = (userId: string) =>
  and(eq(transactions.userId, userId), eq(transactions.reviewStatus, "unreviewed"), isNull(transactions.deletedAt));
const waiting = (userId: string) => and(eq(captures.userId, userId), eq(captures.status, "pending"));

export async function reviewCounts(d1: D1Database, userId: string): Promise<{ needsReview: number; couldntMatch: number }> {
  const db = createDb(d1);
  const [a, b] = await db.batch([
    db.select({ n: count() }).from(transactions).where(unreviewed(userId)),
    db.select({ n: count() }).from(captures).where(waiting(userId)),
  ]);
  return { needsReview: a[0]?.n ?? 0, couldntMatch: b[0]?.n ?? 0 };
}

export async function getInbox(d1: D1Database, userId: string): Promise<ReviewInbox> {
  const db = createDb(d1);
  const [rows, pending] = await db.batch([
    db.select().from(transactions).where(unreviewed(userId)).orderBy(desc(transactions.localDate), desc(transactions.occurredAt)).limit(LIMIT),
    db.select().from(captures).where(waiting(userId)).orderBy(desc(captures.receivedAt)).limit(LIMIT),
  ]);
  const ids = rows.map((r) => r.captureId).filter((x): x is string => !!x);
  const linked = ids.length ? await db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.id, ids))) : [];
  const byId = new Map(linked.map((c) => [c.id, toCapture(c)]));
  return {
    needsReview: rows.map((r) => ({ ...toTransaction(r), capture: r.captureId ? (byId.get(r.captureId) ?? null) : null })),
    couldntMatch: pending.map(toCapture),
  };
}

/** Confirms one captured payment; `remember` files this merchant under the chosen category from now on. */
export async function confirm(d1: D1Database, userId: string, id: string, remember: boolean): Promise<boolean> {
  const db = createDb(d1);
  const [row] = await db
    .update(transactions)
    .set({ reviewStatus: "confirmed", updatedAt: Date.now() })
    .where(and(eq(transactions.id, id), eq(transactions.userId, userId), isNull(transactions.deletedAt)))
    .returning();
  if (!row) return false;
  if (remember && row.payee && row.categoryId) {
    await db
      .insert(categoryRules)
      .values({ userId, match: merchantKey(row.payee), categoryId: row.categoryId })
      .onConflictDoUpdate({ target: [categoryRules.userId, categoryRules.match], set: { categoryId: row.categoryId } });
  }
  return true;
}

export async function confirmAll(d1: D1Database, userId: string): Promise<number> {
  const done = await createDb(d1)
    .update(transactions)
    .set({ reviewStatus: "confirmed", updatedAt: Date.now() })
    .where(unreviewed(userId))
    .returning({ id: transactions.id });
  return done.length;
}

/** Creates the transaction for a waiting capture, and can remember its digits on the account. */
export async function resolveCapture(d1: D1Database, userId: string, id: string, input: z.output<typeof resolveCaptureSchema>) {
  const db = createDb(d1);
  const capture = await db.select().from(captures).where(and(eq(captures.id, id), eq(captures.userId, userId))).get();
  if (!capture || capture.status !== "pending") return { ok: false as const, error: "NOT_FOUND" as const };
  const created = await createTransaction(d1, userId, {
    id: input.transactionId,
    type: input.type,
    amount: input.amount,
    accountId: input.accountId,
    toAccountId: null,
    categoryId: input.categoryId,
    occurredAt: capture.receivedAt,
    localDate: capture.localDate,
    payee: input.payee,
    note: null,
  });
  if (!created.ok) return created;
  // Only a newly made transaction: an existing id (even your own) would skip the
  // account checks in createTransaction and relink a row that isn't this one.
  if (!created.created) return { ok: false as const, error: { kind: "ID_TAKEN" as const } };
  await db.batch([
    db
      .update(transactions)
      .set({ source: capture.channel, reviewStatus: "confirmed", captureId: capture.id })
      .where(and(eq(transactions.id, created.value.id), eq(transactions.userId, userId))),
    db
      .update(captures)
      .set({ status: "resolved", transactionId: created.value.id, accountId: input.accountId, updatedAt: Date.now() })
      .where(and(eq(captures.id, id), eq(captures.userId, userId))),
    ...(input.rememberDigits && capture.last4?.length === 4
      ? [db.insert(accountMatchDigits).values({ accountId: input.accountId, userId, digits: capture.last4 }).onConflictDoNothing()]
      : []),
  ]);
  return { ok: true as const, value: { ...created.value, source: capture.channel, reviewStatus: "confirmed" as const } };
}

/** Removes a message from Review. Removing it again is a success (ADR 0032); one already made into a transaction is not found. */
export async function discardCapture(d1: D1Database, userId: string, id: string): Promise<boolean> {
  const db = createDb(d1);
  const done = await db
    .update(captures)
    .set({ status: "discarded", updatedAt: Date.now() })
    .where(and(eq(captures.id, id), eq(captures.userId, userId), eq(captures.status, "pending")))
    .returning({ id: captures.id });
  if (done.length) return true;
  const gone = await db
    .select({ id: captures.id })
    .from(captures)
    .where(and(eq(captures.id, id), eq(captures.userId, userId), eq(captures.status, "discarded")))
    .get();
  return !!gone;
}
