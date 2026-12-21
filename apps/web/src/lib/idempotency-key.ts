import { newId } from "@trace/shared/id";

// One Idempotency-Key per user action, the same on every retry of it (ADR 0032 amendment 2026-12-21). request() picks
// the key and holds it in `sending` for the synchronous moment the typed client builds the call: Hono's client reads
// the headers function before its first await, so a call made right after `begin` sees this key and no other request
// can slip in between. idempotency-key.test.ts proves it with two requests in flight.

export const IDEMPOTENCY_HEADER = "Idempotency-Key";

let sending: string | undefined;
let scoped: string | undefined;

/** The key of the call being built right now, for the API client's headers. */
export function currentIdempotencyKey(): string | undefined {
  return sending;
}

/** Makes the key for a write: the one a caller scoped to it (a queued save keeps its own), else a new one. */
export function takeKey(): string {
  const key = scoped ?? newId();
  scoped = undefined;
  return key;
}

/**
 * Runs `fn`, whose first (synchronous) step starts a write with request(): that write uses `key` instead of a new one.
 * For a queued save, which sends the same key on every try, across restarts of the app.
 */
export function withKey<T>(key: string, fn: () => T): T {
  scoped = key;
  try {
    return fn();
  } finally {
    scoped = undefined;
  }
}

/** Starts `call` with `key` on its headers. `call` must start its request synchronously (it does: it is the typed client's call). */
export function startWith<T>(key: string | undefined, call: () => T): T {
  sending = key;
  try {
    return call();
  } finally {
    sending = undefined;
  }
}
