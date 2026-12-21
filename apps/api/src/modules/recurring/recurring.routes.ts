import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { RECURRING_BLOCKED, RECURRING_UNITS, isCalendarDate } from "@trace/shared/recurring";
import { createRecurringSchema, updateRecurringSchema } from "@trace/shared/recurring-schemas";
import { TRANSACTION_TYPES } from "@trace/shared/transactions";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { postNext, skipNext } from "./recurring.posting";
import { type RecurringError, createRecurring, deleteRecurring, listRecurring, updateRecurring } from "./recurring.service";

// Recurring transactions (issue #41, ADR 0029): series that repeat, posted by the cron or by a tap.

const SeriesSchema = z
  .object({
    id: z.string(),
    type: z.enum(TRANSACTION_TYPES),
    amount: z.number().openapi({ description: "Paise, always above 0" }),
    accountId: z.string(),
    toAccountId: z.string().nullable(),
    categoryId: z.string().nullable(),
    payee: z.string().nullable(),
    note: z.string().nullable(),
    every: z.number(),
    unit: z.enum(RECURRING_UNITS),
    startDate: z.string(),
    endDate: z.string().nullable(),
    nextDue: z.string().nullable().openapi({ description: "The next date it is due; null once it has ended" }),
    autoPost: z.boolean(),
    paused: z.boolean(),
    blocked: z
      .enum(RECURRING_BLOCKED)
      .nullable()
      .optional()
      .openapi({ description: "Why it no longer adds itself: account (deleted or archived), category (deleted) or failed. Null when fine" }),
    createdAt: z.number(),
    updatedAt: z.number(),
  })
  .openapi("RecurringSeries");

const TransactionSchema = z.record(z.string(), z.unknown()).openapi("RecurringPostedTransaction");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid() });

const list = createRoute({
  method: "get",
  path: "/recurring",
  summary: "Your recurring series, soonest due first",
  responses: { 200: { description: "Series", ...json(z.object({ items: z.array(SeriesSchema) })) }, ...errorResponses(401) },
});
const create = createRoute({
  method: "post",
  path: "/recurring",
  summary: "Add a series. The app makes the id, so retrying returns the same row. A start in the past begins at the next date from today",
  request: { body: json(createRecurringSchema) },
  responses: {
    201: { description: "Created", ...json(SeriesSchema) },
    200: { description: "Already created by an earlier try", ...json(SeriesSchema) },
    ...errorResponses(400, 401, 403, 409, 429),
  },
});
const update = createRoute({
  method: "patch",
  path: "/recurring/{id}",
  summary: "Change any field, or pause (`paused`). Changing the schedule restarts it from the next date on or after today",
  description: baseHeaderDoc,
  request: { params: idParam, body: json(updateRecurringSchema) },
  responses: { 200: { description: "Saved", ...json(SeriesSchema) }, ...errorResponses(400, 401, 403, 404, 429), ...conflictResponse(SeriesSchema) },
});
const remove = createRoute({
  method: "delete",
  path: "/recurring/{id}",
  summary: "Delete a series (what it already posted stays). Deleting it again is a success",
  request: { params: idParam },
  responses: { 204: { description: "Deleted" }, ...errorResponses(400, 401, 403, 404, 429) },
});
const post = createRoute({
  method: "post",
  path: "/recurring/{id}/post",
  summary: "Add the next occurrence now and move the series on. Posting the same occurrence twice adds one transaction",
  description:
    "Send `X-Occurrence: <YYYY-MM-DD>` (the due date you saw) to make a retry safe: if the series is already past that date and that date was posted, the answer is that transaction and the series as it is, nothing is posted twice. A date that was skipped, or a series behind it, is 409 with the series. Without it the post applies to whatever is next.",
  request: { params: idParam },
  responses: {
    200: { description: "The transaction (null if that occurrence was already posted) and the series", ...json(z.object({ transaction: TransactionSchema.nullable(), series: SeriesSchema })) },
    ...errorResponses(400, 401, 403, 404, 409, 429),
  },
});
const skip = createRoute({
  method: "post",
  path: "/recurring/{id}/skip",
  summary: "Skip the next occurrence: the series moves on without adding a transaction",
  description:
    "Send `X-Occurrence: <YYYY-MM-DD>` (the due date you saw) to make a retry safe: if the series is already past that date the answer is the series as it is and nothing is skipped twice (ADR 0032). Without it the skip applies to whatever is next.",
  request: { params: idParam },
  responses: { 200: { description: "The series, moved on", ...json(SeriesSchema) }, ...errorResponses(400, 401, 403, 404, 429), ...conflictResponse(SeriesSchema) },
});

/** Request header with the due date being skipped, so a retried skip is a no-op (ADR 0032). */
const OCCURRENCE_HEADER = "x-occurrence";
const badOccurrenceBody = {
  code: ErrorCode.VALIDATION_ERROR,
  message: "Some details are missing or not valid.",
  issues: [{ path: "X-Occurrence", message: "Send the due date you saw as YYYY-MM-DD." }],
};

function failure(error: RecurringError) {
  if (error.kind === "NOT_FOUND") return { status: 404 as const, body: errorBody(ErrorCode.NOT_FOUND, "That recurring transaction doesn't exist or was deleted.") };
  if (error.kind === "ENDED") return { status: 409 as const, body: errorBody(ErrorCode.CONFLICT, "This series has ended, so there is nothing left to add.") };
  if (error.kind === "ID_TAKEN") return { status: 409 as const, body: errorBody(ErrorCode.CONFLICT, "Something went wrong saving this. Please try again.") };
  if (error.kind === "CONFLICT") return { status: 409 as const, body: conflictBody(error.current) };
  return { status: 400 as const, body: errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", error.issues) };
}

const router = createRouter<AuthVariables>();
router.use("/recurring", requireAuth(), rejectCrossOrigin);
// "/recurring/*" also matches "/recurring": the limiter goes here only, so a write counts once.
router.use("/recurring/*", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);

export const recurringRoutes = router
  .openapi(list, async (c) => c.json({ items: await listRecurring(c.env.DB, c.var.user.id) }, 200))
  .openapi(create, async (c) => {
    const result = await createRecurring(c.env.DB, c.var.user.id, c.req.valid("json"));
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 400 ? c.json(f.body, 400) : c.json(f.body, 409);
    }
    return result.created ? c.json(result.value, 201) : c.json(result.value, 200);
  })
  .openapi(update, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateRecurring(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"), base);
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 400 ? c.json(f.body, 400) : f.status === 409 ? c.json(f.body, 409) : c.json(f.body, 404);
    }
    return c.json(result.value, 200);
  })
  .openapi(remove, async (c) => {
    const result = await deleteRecurring(c.env.DB, c.var.user.id, c.req.valid("param").id);
    if (!result.ok) return c.json(failure(result.error).body, 404);
    return c.body(null, 204);
  })
  .openapi(post, async (c) => {
    const occurrence = c.req.header(OCCURRENCE_HEADER);
    if (occurrence !== undefined && !isCalendarDate(occurrence)) return c.json(badOccurrenceBody, 400);
    const result = await postNext(c.env.DB, c.var.user.id, c.req.valid("param").id, occurrence);
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 400 ? c.json(f.body, 400) : f.status === 404 ? c.json(f.body, 404) : c.json(f.body, 409);
    }
    return c.json({ transaction: result.value.transaction as Record<string, unknown> | null, series: result.value.series }, 200);
  })
  .openapi(skip, async (c) => {
    const occurrence = c.req.header(OCCURRENCE_HEADER);
    if (occurrence !== undefined && !isCalendarDate(occurrence)) return c.json(badOccurrenceBody, 400);
    const result = await skipNext(c.env.DB, c.var.user.id, c.req.valid("param").id, occurrence);
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 404 ? c.json(f.body, 404) : c.json(f.body, 409);
    }
    return c.json(result.value, 200);
  });
