// The anonymised shape of a message the parsers could not use (ADR 0030). The
// phone already masks it; this runs again on the server because the phone is
// not trusted: whatever arrives is reduced until no number, address or link of
// a person can be in it.

export const FORMAT_MAX = 400;
/** Stop adding new formats past this many rows (D1 free tier is small); known ones still count. */
export const FORMAT_ROWS_MAX = 5000;

const EMAIL = /[^\s@<>()]+@[^\s@<>()]+\.[^\s@<>()]+/g;
// UPI ids (name@bank) have no dot after the @.
const UPI = /[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}/g;
const URL = /(?:https?:\/\/|www\.)[^\s]+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}\/[^\s]*/gi;
// +91 98765 43210, 098765-43210 and the like: a run of 10 or more digits with spaces or dashes between.
const PHONE = /\+?\d[\d\s-]{8,}\d/g;
const DIGITS = /\d+/g;

/**
 * Letters and words stay. Emails, links and phone-like numbers become
 * {email}, {upi}, {url}, {phone}; every other digit run becomes 9; spaces collapse;
 * 400 characters at most. Returns null when nothing is left. Applying it twice
 * changes nothing, so a template the phone already masked passes through as it is.
 */
export function sanitizeFormat(text: string | null | undefined): string | null {
  if (!text) return null;
  const out = text
    .replace(EMAIL, "{email}")
    .replace(UPI, "{upi}")
    .replace(URL, "{url}")
    .replace(PHONE, "{phone}")
    .replace(DIGITS, "9")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, FORMAT_MAX)
    .trim();
  return out || null;
}

/** SHA-256 hex of "sender|format": the row id, so the same message shape from the same sender is one row. */
export async function formatId(sender: string, format: string): Promise<string> {
  const bytes = new TextEncoder().encode(`${sender}|${format}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
