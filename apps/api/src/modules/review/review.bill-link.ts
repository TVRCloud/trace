import { transactions } from "@trace/db";
import { and, asc, between, eq, isNull, sql } from "drizzle-orm";
import type { createDb } from "../../lib/db";

/** Days either side of the message that a hand-logged bill payment may be dated. */
const BILL_LINK_DAYS = 3;

/**
 * The transfer you logged by hand for this card bill payment: live, between these two accounts, this amount, dated
 * within BILL_LINK_DAYS of the message and not linked to any message. The nearest in time wins.
 */
export async function findHandLoggedBill(
  db: ReturnType<typeof createDb>,
  userId: string,
  capture: { localDate: string; receivedAt: number },
  accountId: string,
  toAccountId: string,
  amount: number,
) {
  const shift = (days: number) => new Date(Date.parse(`${capture.localDate}T00:00:00Z`) + days * 86_400_000).toISOString().slice(0, 10);
  return db
    .select({ id: transactions.id })
    .from(transactions)
    .where(
      and(
        eq(transactions.userId, userId),
        eq(transactions.type, "transfer"),
        eq(transactions.accountId, accountId),
        eq(transactions.toAccountId, toAccountId),
        eq(transactions.amount, amount),
        isNull(transactions.captureId),
        isNull(transactions.deletedAt),
        between(transactions.localDate, shift(-BILL_LINK_DAYS), shift(BILL_LINK_DAYS)),
      ),
    )
    .orderBy(asc(sql`abs(${transactions.occurredAt} - ${capture.receivedAt})`), asc(transactions.id))
    .limit(1)
    .get();
}
