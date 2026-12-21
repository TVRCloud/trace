import type { D1Database } from "@cloudflare/workers-types";
import { accountMatchDigits, accounts, captures, categoryRules, transactions } from "@trace/db";
import { newId } from "@trace/shared";
import { type ReviewInbox, merchantKey } from "@trace/shared/captures";
import type { resolveCaptureSchema } from "@trace/shared/captures-schemas";
import type { Transaction } from "@trace/shared/transactions";
import { and, count, desc, eq, inArray, isNotNull, isNull, sql } from "drizzle-orm";
import type { z } from "zod";
import { createDb } from "../../lib/db";
import { GUARD_MISSED, isGuardMissed, isUniqueError } from "../../lib/saves";
import { digitsAccounts, digitsReads } from "../captures/capture-decision";
import { toCapture } from "../captures/captures.service";
import { suggestCard } from "../captures/captures.utils";
import { findHandLoggedBill } from "./review.bill-link";
import { type TxError, checkRefs, toTransaction } from "../transactions/transactions.service";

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
  const [rows, pending, ...digitRows] = await db.batch([
    db.select().from(transactions).where(unreviewed(userId)).orderBy(desc(transactions.localDate), desc(transactions.occurredAt)).limit(LIMIT),
    db.select().from(captures).where(waiting(userId)).orderBy(desc(captures.receivedAt)).limit(LIMIT),
    ...digitsReads(db, userId),
  ]);
  const owned = digitsAccounts(digitRows);
  const ids = rows.map((r) => r.captureId).filter((x): x is string => !!x);
  const linked = ids.length ? await db.select().from(captures).where(and(eq(captures.userId, userId), inArray(captures.id, ids))) : [];
  const byId = new Map(linked.map((c) => [c.id, toCapture(c)]));
  return {
    needsReview: rows.map((r) => ({ ...toTransaction(r), capture: r.captureId ? (byId.get(r.captureId) ?? null) : null })),
    // A card bill payment gets the card its digits point at, to preselect as the transfer's "to" account.
    couldntMatch: pending.map((c) => ({ ...toCapture(c), suggestedToAccountId: c.reason === "card_payment" ? suggestCard(owned, c.last4) : null })),
  };
}

/**
 * Confirms one captured payment and returns the confirmed row (its new `updatedAt` is the base for an edit);
 * `remember` files this merchant under the chosen category from now on. The confirm and the rule are one batch, and the
 * rule is an INSERT ... SELECT from the row itself, taking its category as it is in the database at that moment and only
 * while the row is live and still has the payee the key was made from: a concurrent edit or delete can never leave a
 * stale rule, or a rule for a deleted row. The payee is read first only to make the key (lower case, single spaces).
 */
export async function confirm(d1: D1Database, userId: string, id: string, remember: boolean): Promise<Transaction | null> {
  const db = createDb(d1);
  const mine = and(eq(transactions.id, id), eq(transactions.userId, userId), isNull(transactions.deletedAt));
  const confirmed = db.update(transactions).set({ reviewStatus: "confirmed", updatedAt: Date.now() }).where(mine).returning();
  const payee = remember ? (await db.select({ payee: transactions.payee }).from(transactions).where(mine).get())?.payee : null;
  if (!payee) {
    const [row] = await confirmed;
    return row ? toTransaction(row) : null;
  }
  const [rows] = await db.batch([
    confirmed,
    db
      .insert(categoryRules)
      .select(
        db
          .select({
            id: sql<string>`${newId()}`.as("id"),
            userId: transactions.userId,
            match: sql<string>`${merchantKey(payee)}`.as("match"),
            categoryId: sql<string>`${transactions.categoryId}`.as("category_id"),
            createdAt: sql<number>`${Date.now()}`.as("created_at"),
          })
          .from(transactions)
          .where(and(mine, eq(transactions.payee, payee), isNotNull(transactions.categoryId))),
      )
      .onConflictDoUpdate({ target: [categoryRules.userId, categoryRules.match], set: { categoryId: sql`excluded.category_id` } }),
  ]);
  return rows[0] ? toTransaction(rows[0]) : null;
}

/**
 * Puts a confirmed payment back in Review (the Undo of a confirm, so a client can confirm at once and undo on the
 * server): `review_status` goes from `confirmed` back to `unreviewed` and `updatedAt` moves, exactly the two fields
 * confirm changed. A category rule that "remember" saved with the confirm is NOT removed: it is a preference about the
 * merchant, not part of that payment. Already in Review answers that row unchanged (200, a repeat is harmless). A row
 * that is missing, deleted, someone else's or never in Review (no review status: a manual entry) is null.
 */
export async function unconfirm(d1: D1Database, userId: string, id: string): Promise<Transaction | null> {
  const db = createDb(d1);
  const mine = and(eq(transactions.id, id), eq(transactions.userId, userId), isNull(transactions.deletedAt));
  const [changed] = await db
    .update(transactions)
    .set({ reviewStatus: "unreviewed", updatedAt: Date.now() })
    .where(and(mine, eq(transactions.reviewStatus, "confirmed")))
    .returning();
  if (changed) return toTransaction(changed);
  const waitingAlready = await db.select().from(transactions).where(and(mine, eq(transactions.reviewStatus, "unreviewed"))).get();
  return waitingAlready ? toTransaction(waitingAlready) : null;
}

/** Confirms every waiting payment; answers the ids confirmed. */
export async function confirmAll(d1: D1Database, userId: string): Promise<string[]> {
  const done = await createDb(d1)
    .update(transactions)
    .set({ reviewStatus: "confirmed", updatedAt: Date.now() })
    .where(unreviewed(userId))
    .returning({ id: transactions.id });
  return done.map((r) => r.id);
}

type ResolveInput = z.output<typeof resolveCaptureSchema>;
export type ResolveResult = { ok: true; value: Transaction } | { ok: false; error: "NOT_FOUND" | TxError };

/**
 * Creates the transaction for a waiting capture (an expense, an income, or a card bill paid from a bank account as a
 * transfer to the card), and can remember its digits on the account (on the card for a transfer). One write batch:
 * the capture's guarded UPDATE (still pending), GUARD_MISSED, the transaction INSERT and the digits, so a double tap,
 * another device or a failed insert can never leave two transactions or a resolved capture without one. Sending the
 * same `transactionId` again after it landed answers that transaction (ADR 0032); a capture resolved with another
 * transaction, discarded, missing or someone else's is NOT_FOUND, as before.
 *
 * A card bill payment whose bill was already logged by hand (a live transfer between the same two accounts for the same
 * amount, a few days either side, linked to no message) is not booked twice: the message is linked to that transfer
 * (it gets the capture id and is confirmed) and that transfer is the answer, so its `id` is the existing one, not the
 * `transactionId` sent. If the transfer goes away between the read and the write, the guard stops the batch and the
 * resolve runs again as a plain create.
 */
export async function resolveCapture(d1: D1Database, userId: string, id: string, input: ResolveInput, link = true): Promise<ResolveResult> {
  const db = createDb(d1);
  const capture = await db.select().from(captures).where(and(eq(captures.id, id), eq(captures.userId, userId))).get();
  if (!capture) return { ok: false, error: "NOT_FOUND" };
  if (capture.status !== "pending") return landed(d1, userId, capture, input);
  const isTransfer = input.type === "transfer";
  const toAccountId = isTransfer ? (input.toAccountId ?? null) : null;
  const categoryId = isTransfer ? null : (input.categoryId ?? null);
  const issues = await checkRefs(d1, userId, { type: input.type, accountId: input.accountId, toAccountId, categoryId }, true);
  // A card bill payment goes from a bank (any account but a card) to a credit card; checkRefs already proved both
  // are yours, live and not archived.
  if (!issues.length && toAccountId) {
    const types = await db
      .select({ id: accounts.id, type: accounts.type })
      .from(accounts)
      .where(and(eq(accounts.userId, userId), inArray(accounts.id, [input.accountId, toAccountId])));
    const typeOf = (accountId: string) => types.find((a) => a.id === accountId)?.type;
    if (typeOf(input.accountId) === "credit_card") issues.push({ path: "accountId", message: "Pick the account the bill was paid from." });
    if (typeOf(toAccountId) !== "credit_card") issues.push({ path: "toAccountId", message: "Pick the credit card this bill paid." });
  }
  if (issues.length) return { ok: false, error: { kind: "INVALID", issues } };
  const digitsOn = isTransfer ? toAccountId! : input.accountId;
  const now = Date.now();
  const existing = link && toAccountId ? await findHandLoggedBill(db, userId, capture, input.accountId, toAccountId, input.amount) : null;
  const digits =
    input.rememberDigits && capture.last4?.length === 4
      ? [db.insert(accountMatchDigits).values({ accountId: digitsOn, userId, digits: capture.last4 }).onConflictDoNothing()]
      : [];
  const pendingCapture = and(eq(captures.id, id), eq(captures.userId, userId), eq(captures.status, "pending"));
  try {
    if (existing) {
      await db.batch([
        db.update(captures).set({ status: "resolved", transactionId: existing.id, accountId: input.accountId, updatedAt: now }).where(pendingCapture),
        db.run(GUARD_MISSED),
        db
          .update(transactions)
          .set({ captureId: capture.id, reviewStatus: "confirmed", updatedAt: now })
          .where(and(eq(transactions.id, existing.id), eq(transactions.userId, userId), isNull(transactions.captureId), isNull(transactions.deletedAt))),
        // The transfer was linked to another message or deleted since the read: the whole batch rolls back.
        db.run(GUARD_MISSED),
        ...digits,
      ] as unknown as Parameters<typeof db.batch>[0]);
      const linked = await db.select().from(transactions).where(eq(transactions.id, existing.id)).get();
      return linked ? { ok: true, value: toTransaction(linked) } : { ok: false, error: "NOT_FOUND" };
    }
    const done = await db.batch([
      db.update(captures).set({ status: "resolved", transactionId: input.transactionId, accountId: input.accountId, updatedAt: now }).where(pendingCapture),
      // Nothing below applies unless the UPDATE above matched: the capture was still waiting.
      db.run(GUARD_MISSED),
      db
        .insert(transactions)
        .values({
          id: input.transactionId,
          userId,
          type: input.type,
          amount: input.amount,
          accountId: input.accountId,
          toAccountId,
          categoryId,
          occurredAt: capture.receivedAt,
          localDate: capture.localDate,
          payee: input.payee,
          note: null,
          source: capture.channel,
          reviewStatus: "confirmed",
          captureId: capture.id,
          createdAt: now,
          updatedAt: now,
        })
        .returning(),
      ...digits,
    ] as unknown as Parameters<typeof db.batch>[0]);
    const row = (done[2] as (typeof transactions.$inferSelect)[])[0]!;
    return { ok: true, value: toTransaction(row) };
  } catch (error) {
    // Resolved meanwhile (another tap, device or request): the batch stopped at its guard and wrote nothing.
    if (isGuardMissed(error)) {
      const latest = await db.select().from(captures).where(and(eq(captures.id, id), eq(captures.userId, userId))).get();
      if (!latest) return { ok: false, error: "NOT_FOUND" };
      // Still waiting: the transfer it was to link to changed. Book it as a new transaction instead.
      if (latest.status === "pending" && existing) return resolveCapture(d1, userId, id, input, false);
      return landed(d1, userId, latest, input);
    }
    // The transaction id is taken (another row of yours or someone else's): the batch rolled back, the capture still waits.
    if (isUniqueError(error)) return { ok: false, error: { kind: "ID_TAKEN" } };
    throw error;
  }
}

/** A capture that is no longer pending: this same resolve that already landed answers its transaction, else NOT_FOUND. */
async function landed(d1: D1Database, userId: string, capture: typeof captures.$inferSelect, input: ResolveInput): Promise<ResolveResult> {
  if (capture.status !== "resolved" || !capture.transactionId) return { ok: false, error: "NOT_FOUND" };
  const row = await createDb(d1)
    .select()
    .from(transactions)
    .where(and(eq(transactions.id, capture.transactionId), eq(transactions.userId, userId), isNull(transactions.deletedAt)))
    .get();
  if (!row) return { ok: false, error: "NOT_FOUND" };
  // The same id: this resolve landed. Another id is only a retry when the message was linked to a transfer made
  // earlier by hand (that transaction is older than the resolve; one this resolve made has the same timestamp).
  if (capture.transactionId === input.transactionId) return { ok: true, value: toTransaction(row) };
  const linkedEarlier = row.createdAt < capture.updatedAt;
  if (!linkedEarlier) return { ok: false, error: "NOT_FOUND" };
  // A retry only when it asks for what that transfer is; a different request is a conflict that shows the current one.
  const sameAsked =
    row.type === input.type && row.amount === input.amount && row.accountId === input.accountId && (row.toAccountId ?? null) === (input.type === "transfer" ? (input.toAccountId ?? null) : null);
  return sameAsked ? { ok: true, value: toTransaction(row) } : { ok: false, error: { kind: "CONFLICT", current: toTransaction(row) } };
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
