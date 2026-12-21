import { createApiClient } from "@trace/api-client";
import { CLIENT_HEADER, formatClient } from "@trace/shared/telemetry";
import { IDEMPOTENCY_HEADER, currentIdempotencyKey } from "./idempotency-key";
import { REQUEST_TIMEOUT_MS } from "./retry";

// Every request gives up after REQUEST_TIMEOUT_MS (fetch has no timeout of its
// own, so a dead connection used to hang a save for minutes; issue #56). Hono's
// client spreads `init` into each fetch, so a getter hands every request its
// own fresh timeout signal.
const init: RequestInit = {
  credentials: "include",
  get signal() {
    return AbortSignal.timeout(REQUEST_TIMEOUT_MS);
  },
};

// Same origin: the `app` Worker forwards /api to the `api` Worker (ADR 0011),
// and Vite does the same in development. Cookies go with every call.
// Every call says which app and build made it, for the API's logs (ADR 0019).
// The header goes in the third argument, never in the RequestInit: Hono's client
// lets `init.headers` replace its own headers, which drops
// `Content-Type: application/json` and the API then refuses every write.
// Writes made through request() also carry their Idempotency-Key (idempotency-key.ts).
export const api = createApiClient(window.location.origin, init, () => {
  const key = currentIdempotencyKey();
  return { [CLIENT_HEADER]: formatClient("web", __APP_RELEASE__), ...(key ? { [IDEMPOTENCY_HEADER]: key } : {}) };
});
