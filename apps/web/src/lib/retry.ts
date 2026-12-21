// When a save tries again by itself (issue #56). Pure, so the rules are tested.

/** Retries after the first try, at most. */
export const WRITE_RETRIES = 3;
/** One request gives up after this long without a reply. */
export const REQUEST_TIMEOUT_MS = 15_000;
/** No new try starts after this much time has gone; the person decides what next. */
export const WRITE_BUDGET_MS = 20_000;
/** "Weak connection, still saving…" appears after this long. */
export const SLOW_SAVE_MS = 3_000;
/** "Still loading. Your connection seems slow." appears after this long. */
export const SLOW_LOAD_MS = 5_000;

/**
 * Wait before retry `attempt` (1-based): 1 s, 2 s, 4 s, each with ±50%
 * jitter so many tabs or phones don't retry in step. `random` is in [0, 1).
 */
export function backoffDelay(attempt: number, random: number = Math.random()): number {
  const base = 1000 * 2 ** Math.max(0, attempt - 1);
  return Math.round(base * (0.5 + random));
}

/** Waits for a 429's Retry-After, capped so a save never hangs for long. */
export function rateLimitDelay(retryAfterSeconds: number | null): number {
  return Math.min(10_000, Math.max(1000, (retryAfterSeconds ?? 2) * 1000));
}

export type RetryInput = {
  /** Retries already made. */
  attempt: number;
  elapsedMs: number;
  /** The request got no answer (offline, dropped, timed out). */
  network: boolean;
  status: number;
  /** The API's error code: IDEMPOTENCY_IN_PROGRESS means the first try of this same request is still running. */
  code?: string;
  /** navigator.onLine: false means trying again now cannot help. */
  online: boolean;
};

/**
 * Whether a write tries again with the same id. Only failures where the
 * answer never arrived (or a short 429) are retried: the API returns the same
 * row for a repeated create, edit or delete, so a retry is always safe.
 */
export function shouldRetryWrite({ attempt, elapsedMs, network, status, code, online }: RetryInput): boolean {
  if (attempt >= WRITE_RETRIES || elapsedMs >= WRITE_BUDGET_MS) return false;
  if (network) return online;
  // The same key is still being worked on: wait and ask again, the answer will be the first try's.
  if (status === 503 && code === "IDEMPOTENCY_IN_PROGRESS") return true;
  return status === 429 && attempt < 1;
}

/** The longest the pending-saves list waits before trying the server again. */
export const OUTBOX_MAX_WAIT_MS = 5 * 60_000;

/**
 * How long the pending-saves list waits after a 429 or a 5xx before sending
 * again. A 429's Retry-After is honoured as sent (at least 1 s); otherwise
 * 5 s, 10 s, 20 s… by `failures` in a row, with ±50% jitter. Capped at 5 minutes.
 */
export function outboxRetryDelay(failures: number, retryAfterSeconds: number | null, random: number = Math.random()): number {
  if (retryAfterSeconds !== null) return Math.min(OUTBOX_MAX_WAIT_MS, Math.max(1000, retryAfterSeconds * 1000));
  const base = 5000 * 2 ** Math.max(0, failures - 1);
  return Math.min(OUTBOX_MAX_WAIT_MS, Math.round(base * (0.5 + random)));
}
