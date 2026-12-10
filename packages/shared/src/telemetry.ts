// Error tracking and logging, provider-neutral (ADR 0019).
//
// Apps talk only to `ErrorReporter`. Each app has one switch file that picks
// the adapter (Sentry today); moving to another service means writing one new
// adapter and changing that one line. Everything sent anywhere passes through
// `redact` first, so no adapter can leak a password, token, email or amount.

/** Where the event came from. */
export type Platform = "web" | "android" | "api";

/** Context attached to an error: what the person was doing when it happened. */
export type ErrorContext = {
  /** Web route or mobile screen path, e.g. "/transactions" or "/(tabs)/accounts". */
  route?: string;
  /** The API request id (x-request-id) that ties a client error to its server log line. */
  requestId?: string;
  /** Short, non-sensitive labels to filter by. */
  tags?: Record<string, string | number | boolean | undefined>;
  /** Extra detail; redacted before it leaves the device or Worker. */
  extra?: Record<string, unknown>;
};

/** The only error-tracking surface the apps use. */
export type ErrorReporter = {
  /** Reports an error with context. Never throws. */
  captureError(error: unknown, context?: ErrorContext): void;
  /** The signed-in user's id (never email or name), or null after sign-out. */
  setUser(id: string | null): void;
  /** Sets the current route or screen for every later event. */
  setRoute(route: string): void;
  /** A trail of what happened before an error (navigation, API failures). */
  breadcrumb(message: string, data?: Record<string, unknown>): void;
};

/** Reporter that does nothing: used when no service is configured (local dev, tests). */
export const noopReporter: ErrorReporter = {
  captureError: () => {},
  setUser: () => {},
  setRoute: () => {},
  breadcrumb: () => {},
};

/** Request header that says which app and version made an API call: "web/0.6.0", "android/0.6.0". */
export const CLIENT_HEADER = "x-trace-client";
/** Response header with the request id, so clients can attach it to errors. */
export const REQUEST_ID_HEADER = "x-request-id";

export function formatClient(platform: Platform, version: string): string {
  return `${platform}/${version}`;
}

/** Reads the client header; anything unexpected becomes "unknown" (it is user-controlled input). */
export function parseClient(value: string | null | undefined): { platform: string; version: string } {
  const match = /^(web|android|ios)\/([0-9A-Za-z.+-]{1,32})$/.exec(value ?? "");
  return match ? { platform: match[1]!, version: match[2]! } : { platform: "unknown", version: "unknown" };
}

/** A DSN is usable when set and not the "REPLACE_ME" placeholder from the env files. */
export function isConfigured(dsn: string | null | undefined): dsn is string {
  return !!dsn && dsn !== "REPLACE_ME" && dsn.startsWith("https://");
}

// ---- Redaction -------------------------------------------------------------

const MASK = "[redacted]";

/** Keys whose values are never logged or sent, matched case-insensitively as a substring. */
const SENSITIVE_PARTS = [
  "password",
  "passwd",
  "secret",
  "token",
  "authorization",
  "cookie",
  "session",
  "apikey",
  "api_key",
  "email",
  "phone",
  "amount",
  "balance",
  "account_number",
  "accountnumber",
  "iban",
  "dsn",
];

/** Short words matched as the whole key only (as a substring they'd hit "spinner", "fileName"). */
const SENSITIVE_EXACT = new Set(["name", "pin", "otp", "sms", "body", "card", "upi", "vpa", "text", "note", "payee", "merchant"]);

/** Values that look sensitive wherever they appear in text. */
const SENSITIVE_PATTERNS: [RegExp, string][] = [
  [/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, "[email]"],
  [/\b(?:Bearer|Basic)\s+[A-Za-z0-9._~+/=-]+/gi, "[credential]"],
  [/\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+/g, "[jwt]"],
  [/\betk_[A-Za-z0-9]{16,}/g, "[api-key]"],
  // Card, account and phone numbers: 9+ digits, optionally spaced or dashed.
  [/\b\d(?:[ -]?\d){8,}\b/g, "[number]"],
  // UPI ids (name@bank), which the email pattern doesn't catch.
  [/\b[A-Za-z0-9._-]{2,}@[A-Za-z]{2,}\b/g, "[upi]"],
  // Rupee amounts: ₹1,234.50, Rs 349, INR 10.
  [/(?:₹|\bRs\.?|\bINR)\s?\d[\d,]*(?:\.\d+)?/gi, "[amount]"],
];

/** Keys that are known safe even though they contain a sensitive word (e.g. "sessionCount" is fine, "session" is not). */
const SAFE_KEYS = new Set(["userId", "user_id", "requestId", "route", "screen", "event", "status", "method", "path", "durationMs", "platform", "version", "code", "level", "ts"]);

function isSensitiveKey(key: string): boolean {
  if (SAFE_KEYS.has(key)) return false;
  const k = key.toLowerCase();
  return SENSITIVE_EXACT.has(k) || SENSITIVE_PARTS.some((s) => k.includes(s));
}

const PARAMS = "\nparams:";
// A stack frame line ("\n    at f (x.ts:1)"); a fixed-width match, so it runs in linear time on any input.
const FRAME = /\n[ \t]+at /g;

/** Replaces each "\nparams: …" run, up to the next stack frame or the end, with "\nparams: [redacted]". No backtracking regex. */
function cutQueryParams(text: string): string {
  let out = "";
  let from = 0;
  for (let i = text.indexOf(PARAMS); i !== -1; i = text.indexOf(PARAMS, from)) {
    FRAME.lastIndex = i + PARAMS.length;
    const frame = FRAME.exec(text);
    const end = frame ? frame.index : text.length;
    out += text.slice(from, i) + "\nparams: [redacted]";
    from = end;
  }
  return out + text.slice(from);
}

/** Masks sensitive values in text. */
export function redactText(text: string): string {
  // drizzle's DrizzleQueryError message is "Failed query: <sql>\nparams: <values>": the values are a person's data.
  // Values may span lines (a multi-line note), so cut up to the first stack frame or the end.
  text = cutQueryParams(text);
  return SENSITIVE_PATTERNS.reduce((out, [pattern, label]) => out.replace(pattern, label), text);
}

/**
 * Deep copy with every sensitive key masked and sensitive-looking text
 * replaced. Bounded (depth 6, 50 keys, 2 KB strings) so a huge object can't
 * blow the Worker's CPU budget. Errors become { name, message, stack }.
 */
export function redact(value: unknown, depth = 0): unknown {
  if (value == null || typeof value === "number" || typeof value === "boolean") return value;
  if (typeof value === "string") return redactText(value.length > 2048 ? `${value.slice(0, 2048)}…` : value);
  if (typeof value === "bigint") return value.toString();
  if (typeof value === "function" || typeof value === "symbol") return undefined;
  if (depth >= 6) return "[depth]";
  if (value instanceof Error) {
    return { name: value.name, message: redactText(value.message), stack: value.stack ? redactText(value.stack) : undefined };
  }
  if (Array.isArray(value)) return value.slice(0, 50).map((v) => redact(v, depth + 1));
  const out: Record<string, unknown> = {};
  for (const [key, v] of Object.entries(value as Record<string, unknown>).slice(0, 50)) {
    out[key] = isSensitiveKey(key) ? MASK : redact(v, depth + 1);
  }
  return out;
}

/** Any thrown value as an Error with redacted message and stack. */
export function toSafeError(error: unknown): Error {
  const e = error instanceof Error ? error : new Error(typeof error === "string" ? error : "Non-error thrown");
  const safe = new Error(redactText(e.message));
  safe.name = e.name;
  if (e.stack) safe.stack = redactText(e.stack);
  return safe;
}

// ---- Loading a reporter after start-up --------------------------------------

/**
 * A reporter that queues calls until the real one has loaded, so the error
 * SDK can load after first paint (web) or lazily (mobile) without losing the
 * errors that happen first. `attach` swaps in the loaded reporter and replays
 * the queue; attaching `noopReporter` drops it.
 */
export function createBufferedReporter(limit = 50): ErrorReporter & { attach(target: ErrorReporter): void } {
  let target: ErrorReporter | undefined;
  const queue: ((r: ErrorReporter) => void)[] = [];
  const call = (fn: (r: ErrorReporter) => void) => {
    if (target) fn(target);
    else if (queue.length < limit) queue.push(fn);
  };
  return {
    captureError: (error, context) => call((r) => r.captureError(error, context)),
    setUser: (id) => call((r) => r.setUser(id)),
    setRoute: (route) => call((r) => r.setRoute(route)),
    breadcrumb: (message, data) => call((r) => r.breadcrumb(message, data)),
    attach(next) {
      target = next;
      for (const fn of queue.splice(0)) fn(next);
    },
  };
}

// ---- Sentry event scrubbing (used by the Sentry adapters' beforeSend) -------

type Mutable = Record<string, unknown>;

/**
 * Removes personal data from a Sentry event before it leaves the device:
 * user reduced to its id, no IP, no cookies, headers, query strings or
 * request bodies, and every message, exception value, breadcrumb and extra
 * redacted. Kept SDK-agnostic (plain objects) so web and mobile share it.
 */
export function scrubSentryEvent<T>(event: T): T {
  const e = event as Mutable;
  const user = e.user as Mutable | undefined;
  e.user = user?.id ? { id: user.id } : undefined;
  if (e.request) {
    const req = e.request as Mutable;
    e.request = { url: typeof req.url === "string" ? req.url.split("?")[0] : undefined, method: req.method };
  }
  if (typeof e.message === "string") e.message = redactText(e.message);
  const values = (e.exception as Mutable | undefined)?.values as Mutable[] | undefined;
  for (const v of values ?? []) if (typeof v.value === "string") v.value = redactText(v.value);
  if (e.extra) e.extra = redact(e.extra);
  if (e.contexts) e.contexts = redact(e.contexts);
  if (Array.isArray(e.breadcrumbs)) e.breadcrumbs = e.breadcrumbs.map(scrubBreadcrumb);
  return event;
}

/** Redacts one breadcrumb; strips query strings from fetch/navigation URLs. */
export function scrubBreadcrumb<T>(crumb: T): T {
  const b = crumb as Mutable;
  if (typeof b.message === "string") b.message = redactText(b.message);
  if (b.data && typeof b.data === "object") {
    const data = { ...(b.data as Mutable) };
    for (const key of ["url", "from", "to"]) if (typeof data[key] === "string") data[key] = (data[key] as string).split("?")[0];
    b.data = redact(data);
  }
  return crumb;
}
