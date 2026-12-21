import { ApiError, ok } from "./api-error";
import { startWith, takeKey } from "./idempotency-key";
import { markReachable, markUnreachable } from "./connection";
import { backoffDelay, rateLimitDelay, shouldRetryWrite } from "./retry";
import { waitForSignIn } from "./session-expired";

type ResponseLike = { ok: boolean; status: number; headers?: Headers; json(): Promise<unknown> };

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * Sends one API call and returns its body, or throws an ApiError.
 * - A 401 opens the sign-in dialog and sends the same call again after
 *   signing in, so a form keeps its values and its save goes through.
 * - `write: true`: a lost connection or timeout is retried up to 3 times with
 *   backoff and jitter, sending the same request (the same id), which the API
 *   answers with the same row (issue #56). Reads leave retries to TanStack Query.
 *   A write also sends one Idempotency-Key, made here and kept for every retry and sign-in resend of this call, so the
 *   API answers a repeat with the first try's answer without running it again.
 */
export async function request<T>(call: () => Promise<ResponseLike>, { write = false }: { write?: boolean } = {}): Promise<T> {
  // First statement, before any await: a queued save scoped its own key to this call (idempotency-key.ts).
  const key = write ? takeKey() : undefined;
  const started = Date.now();
  let attempt = 0;
  let signIns = 0;
  for (;;) {
    try {
      const body = await ok<T>(startWith(key, call));
      markReachable();
      return body;
    } catch (error) {
      if (!(error instanceof ApiError)) throw error;
      if (!error.network) markReachable();
      else if (!error.timeout) markUnreachable();
      if (error.status === 401 && signIns < 2) {
        signIns += 1;
        await waitForSignIn();
        continue;
      }
      if (!write) throw error;
      const retry = shouldRetryWrite({
        attempt,
        elapsedMs: Date.now() - started,
        network: error.network,
        status: error.status,
        code: error.code,
        online: navigator.onLine,
      });
      if (!retry) throw error;
      attempt += 1;
      await sleep(error.status === 429 ? rateLimitDelay(error.retryAfterSeconds) : backoffDelay(attempt));
    }
  }
}

/**
 * Call options that make an edit safe against a newer change elsewhere: the
 * row's updatedAt the edit started from, as X-Base-Updated-At. Without a base
 * an edit is last-write-wins. Undefined (not `{ headers: undefined }`) when
 * there is none: Hono's client would let an undefined `headers` replace the
 * client-name header it adds to every call.
 */
export function baseOptions(base: number | undefined): { headers: Record<string, string> } | undefined {
  return base === undefined ? undefined : { headers: { "X-Base-Updated-At": String(base) } };
}
