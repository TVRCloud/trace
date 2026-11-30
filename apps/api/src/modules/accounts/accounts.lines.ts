import { accountCards, accounts, creditLines } from "@trace/db";
import type { CardDetails } from "@trace/shared/accounts";
import { and, count, eq, isNull, notExists, sql } from "drizzle-orm";
import type { createDb } from "../../lib/db";

// Credit line helpers for the accounts service (ADR 0028). Every query is scoped by user_id.

type Db = ReturnType<typeof createDb>;

/** The credit line another of this person's cards is on, or null when that card does not exist for them. */
export async function lineOfCard(db: Db, userId: string, accountId: string): Promise<string | null> {
  const row = await db
    .select({ lineId: accountCards.creditLineId })
    .from(accountCards)
    .innerJoin(accounts, eq(accounts.id, accountCards.accountId))
    .where(and(eq(accountCards.accountId, accountId), eq(accountCards.userId, userId), isNull(accounts.deletedAt)))
    .get();
  return row?.lineId ?? null;
}

export async function cardsOnLine(db: Db, userId: string, lineId: string): Promise<number> {
  const row = await db
    .select({ n: count() })
    .from(accountCards)
    .where(and(eq(accountCards.creditLineId, lineId), eq(accountCards.userId, userId)))
    .get();
  return row?.n ?? 0;
}

/** The card row. A card on one bill with its line keeps no days of its own: they live on the line. */
export function cardValues(accountId: string, userId: string, lineId: string, card: CardDetails) {
  const together = card.shareLimitWith !== null && card.billTogether;
  return {
    accountId,
    userId,
    network: card.network,
    nameOnCard: card.nameOnCard,
    lastFour: card.lastFour,
    creditLineId: lineId,
    billTogether: together,
    billDay: together ? null : card.billDay,
    dueDay: together ? null : card.dueDay,
  };
}

/** Writes the days a one-bill card was given onto its line, so every card on that bill follows. */
export function lineDays(db: Db, userId: string, lineId: string, card: CardDetails) {
  if (card.shareLimitWith === null || !card.billTogether || (card.billDay === null && card.dueDay === null)) return [];
  return [
    db
      .update(creditLines)
      .set({ billDay: card.billDay, dueDay: card.dueDay, updatedAt: Date.now() })
      .where(and(eq(creditLines.id, lineId), eq(creditLines.userId, userId))),
  ];
}

/** Removes a line once no card is on it (run after the card rows moved or went, in the same batch). */
export function dropEmptyLine(db: Db, userId: string, lineId: string) {
  return db
    .delete(creditLines)
    .where(
      and(
        eq(creditLines.id, lineId),
        eq(creditLines.userId, userId),
        notExists(db.select({ one: sql`1` }).from(accountCards).where(eq(accountCards.creditLineId, lineId))),
      ),
    );
}
