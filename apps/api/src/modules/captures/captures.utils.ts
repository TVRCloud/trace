import { type CaptureItem, type CaptureParsed, merchantKey } from "@trace/shared/captures";

// Pure parts of capture ingest (ADR 0025): matching an account by its last
// digits and a category by a saved rule.

export type DigitsAccount = { id: string; type: string; digits: string[] };

/**
 * The one account whose saved digits match (old account-match, steps 1-2):
 * exact 4 digits first; a 3-digit mask matches digits ending with it. More
 * than one match, or none: null (the capture waits in Review).
 */
export function matchAccount(accounts: readonly DigitsAccount[], last4: string | null): string | null {
  if (!last4) return null;
  const hits = accounts.filter((a) => a.digits.some((d) => (last4.length === 4 ? d === last4 : d.endsWith(last4))));
  return hits.length === 1 ? hits[0]!.id : null;
}

/**
 * The card a card bill payment waiting in Review most likely paid: the one live credit card whose card last 4 or
 * bank-message digits match (same rules as matchAccount). Null when none or more than one card matches.
 */
export function suggestCard(accounts: readonly DigitsAccount[], last4: string | null): string | null {
  return matchAccount(accounts.filter((a) => a.type === "credit_card"), last4);
}

/** The category of the first rule whose merchant text appears in this merchant (old "contains" rules). */
export function matchRule(rules: readonly { match: string; categoryId: string }[], merchant: string | null): string | null {
  if (!merchant) return null;
  const key = merchantKey(merchant);
  return rules.find((r) => key.includes(r.match))?.categoryId ?? null;
}

/** Drops repeats inside one batch (the same message sent twice), keeping the first. */
export function uniqueByHash(items: readonly CaptureItem[]): CaptureItem[] {
  const seen = new Set<string>();
  return items.filter((i) => (seen.has(i.contentHash) ? false : (seen.add(i.contentHash), true)));
}

/**
 * Whether a newer parser's read of a waiting capture is better than the stored one (re-read, ADR 0027
 * amendment): it finds the amount and type the stored read lacked, or it is more confident without losing
 * them. An equal or worse read never replaces the stored one.
 */
export function isBetterRead(stored: { amount: number | null; type: string | null; confidence: number }, p: CaptureParsed): boolean {
  const hadMoney = !!stored.amount && !!stored.type;
  const hasMoney = p.kind === "money" && !!p.amount && !!p.type;
  if (!hadMoney && hasMoney) return true;
  if (hadMoney && !hasMoney) return false;
  return p.confidence > stored.confidence;
}
