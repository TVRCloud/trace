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

/** How close in time the SMS and the notification of one payment arrive (ADR 0025 amendment). */
export const CROSS_CHANNEL_WINDOW_MS = 10 * 60_000;

export type DuplicateCandidate = {
  id: string;
  channel: string;
  receivedAt: number;
  type: string | null;
  amount: number | null;
  last4: string | null;
  merchant: string | null;
  ref: string | null;
  transactionId: string | null;
};

/** Equal keys, or one contains the other as whole words with at least 4 letters ("pay" or "upi" alone never joins two). */
function sameMerchant(a: string, b: string): boolean {
  if (a === b) return true;
  const [short, long] = a.length <= b.length ? [a, b] : [b, a];
  return short.length >= 4 && ` ${long} `.includes(` ${short} `);
}

/**
 * The earlier capture that is the same payment arriving by the other channel (an SMS and a bank-app notification
 * of one payment): another channel, same type and amount, within ten minutes, the same card or account digits, and
 * a compatible reference and merchant. Two different references are two payments; with no digits on one side only
 * an equal reference joins them. Without an equal reference, both sides must name a merchant and the names must agree
 * (equal, or one inside the other as whole words of 4+ letters); a missing merchant never matches. Null when none.
 */
export function findCrossChannelDuplicate(
  candidates: readonly DuplicateCandidate[],
  item: { channel: string; receivedAt: number; parse: CaptureParsed },
): DuplicateCandidate | null {
  const p = item.parse;
  if (p.kind !== "money" || !p.amount || !p.type) return null;
  const merchant = p.merchant ? merchantKey(p.merchant) : null;
  const hits = candidates.filter((c) => {
    if (c.channel === item.channel || c.type !== p.type || c.amount !== p.amount) return false;
    if (Math.abs(c.receivedAt - item.receivedAt) > CROSS_CHANNEL_WINDOW_MS) return false;
    const sameRef = !!c.ref && !!p.ref && c.ref === p.ref;
    if (c.ref && p.ref && !sameRef) return false;
    const digitsKnown = !!c.last4 && !!p.last4;
    if (digitsKnown ? c.last4 !== p.last4 : !sameRef) return false;
    if (sameRef) return true;
    // No shared reference: both sides must name a merchant, and the names must agree. A missing merchant is no match.
    const theirs = c.merchant ? merchantKey(c.merchant) : null;
    return !!merchant && !!theirs && sameMerchant(merchant, theirs);
  });
  hits.sort((a, b) => Math.abs(a.receivedAt - item.receivedAt) - Math.abs(b.receivedAt - item.receivedAt));
  return hits[0] ?? null;
}
