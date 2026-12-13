// The anonymised shape of a message the parsers could not use (ADR 0030). The
// phone already masks it; this runs again on the server because the phone is
// not trusted: whatever arrives is reduced until no number, address or link of
// a person can be in it.

export const FORMAT_MAX = 400;
/** Stop adding new formats past this many rows (D1 free tier is small); known ones still count. */
export const FORMAT_ROWS_MAX = 5000;
/** At most this many outlines are recorded from one sync request, so one account cannot fill the table. */
export const FORMATS_PER_REQUEST = 5;

const EMAIL = /[^\s@<>()]+@[^\s@<>()]+\.[^\s@<>()]+/g;
// UPI ids (name@bank) have no dot after the @.
const UPI = /[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}/g;
const URL = /(?:https?:\/\/|www\.)[^\s]+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}\/[^\s]*/gi;
// +91 98765 43210, 098765-43210 and the like: a run of 10 or more digits with spaces or dashes between.
const PHONE = /\+?\p{Nd}[\p{Nd}\s-]{8,}\p{Nd}/gu;
// Digits of any script (Devanagari, full width), not only 0-9.
const DIGITS = /\p{Nd}+/gu;

// Words a bank message is built from. Any other word (a person's or shop's name,
// a note someone typed) becomes {w}, so names never reach the table or the logs.
// Keep it to the vocabulary of the messages, never names of people.
export const VOCAB = new Set(
  `a ac acct account accounts active added again alert amount amt an and any app apply at atm auto autopay available avbl avl
  bal balance bank be been beneficiary bill blocked by call can cancel card cash cc charge charges check clear cleared closing
  collect contact cr credit credited current customer cvv date day days dear debit debited deducted deposit deposited details
  do dr due e emi end ending eur failed fee fees for fraud from fund funds gbp has have helpline hold if imps in info inr into is
  it its kindly last limit linked mandate max min minimum mmt mobile month mr mrs ms neft net new no not notice now of on online
  only or otp outstanding paid pay payee payment payments pending per please pos posted purchase purchased ref refund refunded
  reg registered remaining reply request requested reversal reversed rs rtgs salary savings sb sbi sent service share sms
  spend spent statement status successful successfully sum team thank thanks the this to total towards transaction
  transactions transfer transferred txn upi usd use used using vpa via wallet was we will with withdrawal withdrawn you your
  about c click email help mail ok visit x xx xxx xxxx
  emandate registration created modified revoked cancelled canceled paused resumed standing instruction
  si nach ecs renewal subscription scheduled executed
  hdfc icici axis kotak idfc indusind yes pnb canara union federal rbl au paytm phonepe gpay amazon payzapp citi hsbc sc`
    .split(/\s+/)
    .filter(Boolean),
);
// Letters of any script, so a name written in Hindi or Tamil is masked like one in English.
const WORDS = /\{[a-z]+\}|[\p{L}\p{M}]+/gu;

/** Every word not in the bank-message vocabulary becomes {w}; runs of them merge into one. */
function maskWords(text: string): string {
  return text
    .replace(WORDS, (w) => (w.startsWith("{") || VOCAB.has(w.toLowerCase()) ? w : "{w}"))
    .replace(/\{w\}(?:[\s.'&-]*\{w\})+/g, "{w}");
}

// A bank sender id (VM-HDFCBK, AD-ICICIT, HDFCBK) or an app package name; anything else, such as a phone number
// or a person's name from a sender the person allowed, is not kept.
const DLT_SENDER = /^(?:[A-Z]{2}-)?[A-Z0-9]{6}(?:-[A-Z])?$/;
const PACKAGE = /^[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+$/;

/**
 * The sender as stored and logged: an SMS sender kept only when it is a bank header id (upper case, six characters,
 * optional `VM-` prefix and `-S` suffix); a notification's app package name kept as it is; anything else is {other}.
 */
export function sanitizeSender(sender: string | null | undefined, packageName?: string | null): string {
  const s = (sender ?? "").trim();
  if (s) return DLT_SENDER.test(s) ? s : "{other}";
  const p = (packageName ?? "").trim();
  if (p) return PACKAGE.test(p) ? p : "{other}";
  return "unknown";
}

/**
 * Words from the bank-message vocabulary stay; every other word (names, notes) becomes {w}. Emails, links and phone-like numbers become
 * {email}, {upi}, {url}, {phone}; every other digit run becomes 9; spaces collapse;
 * 400 characters at most. Returns null when nothing is left. Applying it twice
 * changes nothing, so a template the phone already masked passes through as it is.
 */
export function sanitizeFormat(text: string | null | undefined): string | null {
  if (!text) return null;
  const out = maskWords(
    text
    .replace(EMAIL, "{email}")
    .replace(UPI, "{upi}")
    .replace(URL, "{url}")
    .replace(PHONE, "{phone}")
    .replace(DIGITS, "9"),
  )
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
