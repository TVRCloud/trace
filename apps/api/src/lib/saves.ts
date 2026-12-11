import { z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { sql } from "drizzle-orm";
import { ErrorSchema } from "./errors";

// Saves that survive a weak connection (ADR 0032, issue #56): helpers every
// write route shares. Creates are idempotent by id, deletes count a repeat as
// success, and an edit can carry the `updatedAt` it was based on.

/** Request header with the `updatedAt` (Unix ms) the edit was made from. Optional: without it the edit is last-write-wins. */
export const BASE_HEADER = "x-base-updated-at";

/** True for SQLite's UNIQUE (primary key or unique index) failure, however D1 wraps it. */
export function isUniqueError(e: unknown): boolean {
  return e instanceof Error && /UNIQUE constraint failed/i.test(`${e.message} ${String(e.cause ?? "")}`);
}

/**
 * A batch statement placed right after a guarded UPDATE: when that UPDATE matched no row, it fails, and D1 rolls the
 * whole batch back (a batch is one transaction), so nothing after the guard applies. SQLite has no RAISE outside
 * triggers; `json()` of text that is not JSON is the error, and `case` only evaluates it when `changes()` is 0.
 */
export const GUARD_MISSED = sql`select case when changes() = 0 then json('guard missed') end`;

/**
 * True when a batch failed because its guard (GUARD_MISSED) matched nothing: the row changed or went away.
 * It matches SQLite's "malformed JSON" text, so a batch that also runs `json()` on bad data of its own would read as a
 * guard miss. No guarded batch does today; keep `json()` on stored text out of guarded batches, or give the guard its
 * own error. Checked on production D1 (docs/progress.md).
 */
export function isGuardMissed(e: unknown): boolean {
  return e instanceof Error && /malformed JSON/i.test(`${e.message} ${String(e.cause ?? "")}`);
}

/**
 * The base `updatedAt` from the header: undefined when absent, null when it is
 * not a whole non-negative number (the route answers 400).
 */
export function parseBase(value: string | undefined): number | undefined | null {
  if (value === undefined || value === "") return undefined;
  const n = Number(value);
  return Number.isSafeInteger(n) && n >= 0 ? n : null;
}

/**
 * Whether the row already holds every field the edit sends: a retried edit
 * whose first try landed (the response was lost) is a success, not a conflict.
 * Compares by value; a key the row does not have counts as different.
 */
export function alreadyApplied(input: Record<string, unknown>, current: Record<string, unknown>): boolean {
  return Object.entries(input).every(([k, v]) => v === undefined || (k in current && JSON.stringify(current[k]) === JSON.stringify(v)));
}

export const CONFLICT_MESSAGE = "This was changed on another device. Check it and save again.";

/** The 409 body for a stale edit: the error shape (ADR 0016) plus the row as it is now. */
export function conflictBody<T>(current: T) {
  return { code: ErrorCode.CONFLICT, message: CONFLICT_MESSAGE, current };
}

/** OpenAPI for a route's 409: the error shape, with `current` when it is a stale edit. */
export function conflictResponse<T extends z.ZodType>(row: T) {
  return {
    409: {
      description: "Conflict: a duplicate, or (with `current`) the row changed since the base `updatedAt` you sent",
      content: { "application/json": { schema: ErrorSchema.extend({ current: row.optional() }) } },
    },
  };
}

/** OpenAPI header doc for routes that take the base `updatedAt`. */
export const baseHeaderDoc = `Send \`X-Base-Updated-At: <updatedAt>\` (the value you edited from) to get 409 \`CONFLICT\` with \`current\` when it changed on another device; without it the edit is last-write-wins (ADR 0032).`;

/** The 400 body for a base header that is not a number. */
export const badBaseBody = {
  code: ErrorCode.VALIDATION_ERROR,
  message: "Some details are missing or not valid.",
  issues: [{ path: "X-Base-Updated-At", message: "Send the updatedAt you edited from, in milliseconds." }],
};
