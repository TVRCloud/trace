import { newId } from "@trace/shared";
import { accountCards, accounts, creditLines } from "@trace/db";
import type { CardDetails } from "@trace/shared/accounts";
import { sameInstitution } from "@trace/shared/institutions";
import { and, count, eq, isNull, ne, notExists, sql } from "drizzle-orm";
import type { BatchItem } from "drizzle-orm/batch";
import type { createDb } from "../../lib/db";

// Credit line helpers for the accounts service (ADR 0028). Every query is scoped by user_id.

type Db = ReturnType<typeof createDb>;

/** The credit line another of this person's cards is on, and that card's bank, or null when that card does not exist for them. */
export async function lineOfCard(
  db: Db,
  userId: string,
  accountId: string,
): Promise<{ lineId: string; institution: string | null } | null> {
  const row = await db
    .select({ lineId: accountCards.creditLineId, institution: accounts.institution })
    .from(accountCards)
    .innerJoin(accounts, eq(accounts.id, accountCards.accountId))
    .where(and(eq(accountCards.accountId, accountId), eq(accountCards.userId, userId), isNull(accounts.deletedAt)))
    .get();
  return row ? { lineId: row.lineId, institution: row.institution ?? null } : null;
}

/**
 * Whether a live card on the line, other than `selfId`, is from a bank other than `institution` (ADR 0028 amendment).
 * A card of no known bank never clashes, and with no `institution` nothing is read.
 */
export async function bankClash(
  db: Db,
  userId: string,
  lineId: string,
  selfId: string,
  institution: string | null,
): Promise<boolean> {
  if (!institution) return false;
  const rows = await db
    .select({ institution: accounts.institution })
    .from(accountCards)
    .innerJoin(accounts, eq(accounts.id, accountCards.accountId))
    .where(
      and(
        eq(accountCards.creditLineId, lineId),
        eq(accountCards.userId, userId),
        ne(accountCards.accountId, selfId),
        isNull(accounts.deletedAt),
        isNull(accounts.archivedAt),
      ),
    );
  return rows.some((r) => !sameInstitution(institution, r.institution));
}

/** How many live cards are on a line: a closed (archived) card does not make a limit "shared". */
export async function cardsOnLine(db: Db, userId: string, lineId: string): Promise<number> {
  const row = await db
    .select({ n: count() })
    .from(accountCards)
    .innerJoin(accounts, eq(accounts.id, accountCards.accountId))
    .where(
      and(
        eq(accountCards.creditLineId, lineId),
        eq(accountCards.userId, userId),
        isNull(accounts.deletedAt),
        isNull(accounts.archivedAt),
      ),
    )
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

/**
 * Writes the days a one-bill card was given onto its line, so every card on that bill follows. A new card that gives
 * no days leaves the line's days alone; on an edit (`editing`) clearing both days clears them.
 */
export function lineDays(db: Db, userId: string, lineId: string, card: CardDetails, editing = false) {
  if (card.shareLimitWith === null || !card.billTogether) return [];
  if (!editing && card.billDay === null && card.dueDay === null) return [];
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

/** Sets a line's limit (null clears it). */
export function setLineLimit(db: Db, userId: string, lineId: string, creditLimit: number | null) {
  return db
    .update(creditLines)
    .set({ creditLimit, updatedAt: Date.now() })
    .where(and(eq(creditLines.id, lineId), eq(creditLines.userId, userId)));
}

type LinePlan = { ok: true; lineId: string; writes: BatchItem<"sqlite">[] } | { ok: false; error: "BAD_LINK" | "BANK_MISMATCH" };

/**
 * Which line a card ends up on after an edit: another card's line, its own line when it shares with nobody (a new
 * one when it leaves a shared line), and what happens to the line's limit. `card` undefined means the edit does not
 * touch the card. `institution` is the bank after the edit and `bankChanged` whether this edit changes it: a shared
 * limit stays within one bank (ADR 0028 amendment).
 */
export async function lineForEdit(
  db: Db,
  userId: string,
  id: string,
  oldLine: string | undefined,
  card: CardDetails | null | undefined,
  institution: string | null,
  bankChanged: boolean,
): Promise<LinePlan> {
  if (!card) {
    // A new bank while the card stays on a shared line: it must leave the line in the same edit (card.shareLimitWith null).
    if (card === undefined && oldLine && bankChanged && (await bankClash(db, userId, oldLine, id, institution))) {
      return { ok: false, error: "BANK_MISMATCH" };
    }
    return { ok: true, lineId: oldLine ?? "", writes: [] };
  }
  if (card.shareLimitWith) {
    const shared = card.shareLimitWith === id ? null : await lineOfCard(db, userId, card.shareLimitWith);
    if (!shared) return { ok: false, error: "BAD_LINK" };
    const target = shared.lineId;
    // Checked when the card joins another line or changes bank, so an edit to a card already on a line is not refused.
    if (
      (target !== oldLine || bankChanged) &&
      (!sameInstitution(institution, shared.institution) || (await bankClash(db, userId, target, id, institution)))
    ) {
      return { ok: false, error: "BANK_MISMATCH" };
    }
    // On the line it already shares, the limit typed here edits it for every card (empty clears it); joining another
    // line sets that line's limit only when one was typed.
    const writes = target === oldLine || card.creditLimit !== null ? [setLineLimit(db, userId, target, card.creditLimit)] : [];
    return { ok: true, lineId: target, writes };
  }
  if (oldLine && (await cardsOnLine(db, userId, oldLine)) <= 1) {
    // No other live card on the line (a closed card does not count): the limit is this card's, edit it in place.
    return { ok: true, lineId: oldLine, writes: [setLineLimit(db, userId, oldLine, card.creditLimit)] };
  }
  const lineId = newId();
  return { ok: true, lineId, writes: [db.insert(creditLines).values({ id: lineId, userId, creditLimit: card.creditLimit })] };
}
