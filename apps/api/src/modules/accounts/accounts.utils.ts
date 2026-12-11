import type { accountCards, accountMatchDigits, accounts, creditLines } from "@trace/db";
import { type ApiErrorBody, ErrorCode } from "@trace/shared";
import { type Account, SHARE_LIMIT_BANK_MESSAGE } from "@trace/shared/accounts";
import { SAVINGS_TYPE_MESSAGE } from "@trace/shared/money-plan-schemas";
import { CONFLICT_MESSAGE } from "../../lib/saves";
import type { AccountsError } from "./accounts.service";

// Pure helpers for the accounts service: turning rows into the API shape.

export type BalanceRow = { id: string | null; delta: number | null; n: number };
type AccountRow = typeof accounts.$inferSelect;
type CardRow = typeof accountCards.$inferSelect;
type DigitsRow = typeof accountMatchDigits.$inferSelect;
type LineRow = typeof creditLines.$inferSelect;

/** One account in the API shape: opening balance plus its transactions, card and digits. */
export function toAccount(
  row: AccountRow,
  balances: readonly BalanceRow[],
  cards: readonly CardRow[],
  digits: readonly DigitsRow[],
  lines: readonly LineRow[],
): Account {
  let delta = 0;
  let used = 0;
  for (const b of balances) {
    if (b.id !== row.id) continue;
    delta += b.delta ?? 0;
    used += b.n;
  }
  const card = row.type === "credit_card" ? cards.find((c) => c.accountId === row.id) : undefined;
  // The limit is the credit line's; a card on one bill with its line also uses the line's bill and due day.
  const line = card ? lines.find((l) => l.id === card.creditLineId) : undefined;
  return {
    id: row.id,
    name: row.name,
    type: row.type,
    openingBalance: row.openingBalance,
    balance: row.openingBalance + delta,
    color: row.color ?? null,
    institution: row.institution ?? null,
    sortOrder: row.sortOrder,
    archivedAt: row.archivedAt ?? null,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    hasTransactions: used > 0,
    countsAsSavings: row.countsAsSavings,
    card: card
      ? {
          network: card.network ?? null,
          nameOnCard: card.nameOnCard ?? null,
          lastFour: card.lastFour ?? null,
          creditLimit: line?.creditLimit ?? null,
          billDay: (card.billTogether ? line?.billDay : card.billDay) ?? null,
          dueDay: (card.billTogether ? line?.dueDay : card.dueDay) ?? null,
          creditLineId: card.creditLineId,
          billTogether: card.billTogether,
        }
      : null,
    matchDigits: digits
      .filter((d) => d.accountId === row.id)
      .map((d) => d.digits)
      .sort(),
  };
}

const MESSAGES: Record<AccountsError, { status: 400 | 404 | 409; code: string; message: string }> = {
  BAD_LINK: { status: 400, code: ErrorCode.VALIDATION_ERROR, message: "Pick one of your credit cards to share the limit with." },
  BANK_MISMATCH: { status: 400, code: ErrorCode.VALIDATION_ERROR, message: SHARE_LIMIT_BANK_MESSAGE },
  SAVINGS_TYPE: { status: 400, code: ErrorCode.VALIDATION_ERROR, message: SAVINGS_TYPE_MESSAGE },
  NOT_FOUND: { status: 404, code: ErrorCode.NOT_FOUND, message: "That account doesn't exist or was deleted." },
  LIMIT: { status: 409, code: ErrorCode.LIMIT_REACHED, message: "You've reached 100 accounts. Archive or delete one to add another." },
  ID_TAKEN: { status: 409, code: ErrorCode.CONFLICT, message: "Something went wrong saving this account. Please try again." },
  CONFLICT: { status: 409, code: ErrorCode.CONFLICT, message: CONFLICT_MESSAGE },
  HAS_TRANSACTIONS: {
    status: 409,
    code: ErrorCode.IN_USE,
    message: "This account has transactions, so it can't be deleted. Archive it instead: its history stays.",
  },
};

/** The status and body an accounts failure is answered with (ADR 0016). A bad share (no such card, another bank) points at its field. */
export function accountsFailure(error: AccountsError) {
  const { status, code, message } = MESSAGES[error];
  const onShareField = error === "BAD_LINK" || error === "BANK_MISMATCH";
  const field = onShareField ? "card.shareLimitWith" : error === "SAVINGS_TYPE" ? "countsAsSavings" : null;
  const body: ApiErrorBody = field ? { code, message, issues: [{ path: field, message }] } : { code, message };
  return { status, body };
}
