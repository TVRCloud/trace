// Retry safety of every write route (ADR 0032). Only a route of kind `idempotency-key` is replayed by the
// `Idempotency-Key` header (lib/idempotency.ts, ADR 0032 amendment 2026-12-21). Every other kind is safe by design, so
// the middleware passes those through untouched: released mobile builds send keys of their own (reused per sheet or
// screen) and must never be replayed or refused. A new route that cannot be made safe by design picks `idempotency-key`.
//
// A client may send the same write twice (weak connection, a second tap, the
// pending list), so each non-GET route has to say why a repeat is harmless. write-safety.test.ts fails when a route is
// registered without an entry here (or an entry has no route).

export const WRITE_SAFETY_KINDS = {
  "client-id": "A create made with an id the client picked: a repeat returns the row (200), never a second one.",
  "base-updated-at": "An edit that may carry X-Base-Updated-At: a stale copy is a 409 with `current`, a landed retry is a 200.",
  "repeat-is-success": "A delete or restore: doing it again answers the same success as the first time.",
  "x-occurrence": "A recurring action that takes X-Occurrence (the due date the person saw): a repeat does not apply twice.",
  natural: "Sets a state or marks something done: applying it again leaves the same result (idempotent by nature).",
  "not-applicable": "Not our write: sign-in and account calls handled by Better Auth.",
  "idempotency-key": "Not safe to repeat by itself; the API replays the first 2xx answer for a repeat with the same Idempotency-Key (one per user action; the web sends one on every write). Without a key it runs again.",
  "manual-only": "Not safe to repeat by itself; the only client never retries it automatically (the person presses again on purpose).",
} as const;

export type WriteSafety = keyof typeof WRITE_SAFETY_KINDS;

/** "METHOD /path" exactly as the app registers it (Hono path syntax). */
export const WRITE_SAFETY: Record<string, WriteSafety> = {
  "POST /api/transactions": "client-id",
  "PATCH /api/transactions/:id": "base-updated-at",
  "DELETE /api/transactions/:id": "repeat-is-success",
  "POST /api/transactions/:id/restore": "repeat-is-success",

  "POST /api/accounts": "client-id",
  "PATCH /api/accounts/:id": "base-updated-at",
  "DELETE /api/accounts/:id": "repeat-is-success",
  "PUT /api/accounts/order": "natural",

  "POST /api/budgets": "client-id",
  "PATCH /api/budgets/:id": "base-updated-at",
  "DELETE /api/budgets/:id": "repeat-is-success",

  "POST /api/categories": "client-id",
  "PATCH /api/categories/:id": "base-updated-at",
  "PUT /api/categories/buckets": "natural",

  "POST /api/recurring": "client-id",
  "PATCH /api/recurring/:id": "base-updated-at",
  "DELETE /api/recurring/:id": "repeat-is-success",
  "POST /api/recurring/:id/post": "x-occurrence",
  "POST /api/recurring/:id/skip": "x-occurrence",

  "PATCH /api/settings": "base-updated-at",

  "POST /api/captures/sync": "natural",
  "POST /api/captures/reread": "natural",

  "POST /api/review/transactions/:id/confirm": "natural",
  "POST /api/review/transactions/:id/unconfirm": "natural",
  "POST /api/review/confirm-all": "natural",
  "POST /api/review/captures/:id/resolve": "natural",
  "DELETE /api/review/captures/:id": "repeat-is-success",

  "POST /api/notifications/:id/read": "natural",
  "POST /api/notifications/read-all": "natural",
  "DELETE /api/notifications/:id": "repeat-is-success",
  "PATCH /api/notifications/settings": "natural",
  "PUT /api/notifications/endpoints": "natural",
  "DELETE /api/notifications/endpoints/current": "repeat-is-success",
  "POST /api/notifications/test": "natural",

  "POST /api/admin/announcements": "idempotency-key",
  "POST /api/admin/announcements/preview": "natural",
  "PUT /api/admin/config/:key": "base-updated-at",
  "PUT /api/admin/config/*": "natural",

  "POST /api/auth/*": "not-applicable",
};
