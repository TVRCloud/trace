import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { confirmSchema, resolveCaptureSchema } from "@trace/shared/captures-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { conflictBody } from "../../lib/saves";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { confirm, confirmAll, discardCapture, getInbox, resolveCapture, reviewCounts, unconfirm } from "./review.service";

// Captured bank messages and the Review inbox (ADR 0025).

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid() });
const anyObject = z.record(z.string(), z.unknown());

const inbox = createRoute({
  method: "get",
  path: "/review",
  summary: "Captured payments to confirm, and messages that couldn't be matched",
  responses: { 200: { description: "Inbox", ...json(z.object({ needsReview: z.array(anyObject), couldntMatch: z.array(anyObject) })) }, ...errorResponses(401) },
});

const counts = createRoute({
  method: "get",
  path: "/review/counts",
  summary: "How many wait in Review (the tab badge)",
  responses: { 200: { description: "Counts", ...json(z.object({ needsReview: z.number(), couldntMatch: z.number() })) }, ...errorResponses(401) },
});

const confirmOne = createRoute({
  method: "post",
  path: "/review/transactions/{id}/confirm",
  summary: "Confirm a captured payment (optionally remember its category for this merchant)",
  request: { params: idParam, body: json(confirmSchema) },
  responses: {
    200: { description: "Confirmed: its id and the confirmed row (take its updatedAt as the base for an edit)", ...json(z.object({ id: z.string(), transaction: anyObject })) },
    ...errorResponses(400, 401, 403, 404),
  },
});

const unconfirmOne = createRoute({
  method: "post",
  path: "/review/transactions/{id}/unconfirm",
  summary: "Put a confirmed payment back in Review (Undo of a confirm)",
  description:
    "Sets the payment's review status from `confirmed` back to `unreviewed` and moves its `updatedAt`. A category rule that `remember` saved at confirm time is kept. A payment already waiting in Review answers 200 with the row as it is. Missing, deleted, someone else's, or never in Review (a manual entry) is 404 NOT_FOUND.",
  request: { params: idParam },
  responses: {
    200: { description: "Back in Review: its id and the row (take its updatedAt as the base for an edit)", ...json(z.object({ id: z.string(), transaction: anyObject })) },
    ...errorResponses(400, 401, 403, 404),
  },
});

const confirmEvery = createRoute({
  method: "post",
  path: "/review/confirm-all",
  summary: "Confirm every captured payment waiting in Review",
  responses: { 200: { description: "How many, and which", ...json(z.object({ confirmed: z.number(), ids: z.array(z.string()) })) }, ...errorResponses(401, 403) },
});

const resolve = createRoute({
  method: "post",
  path: "/review/captures/{id}/resolve",
  summary: "Make the transaction for a message that couldn't be matched (a card bill payment as a transfer to the card)",
  description:
    "Expense or income: `categoryId` required, no `toAccountId`. Transfer (a card bill paid from a bank account): `accountId` is the bank, `toAccountId` the credit card (yours, live, not archived, not the same account), no `categoryId`; anything else is 400 VALIDATION_ERROR with `issues`. Sending the same `transactionId` again after it landed answers that transaction (200). A message already resolved with another transaction, removed, or not yours is 404 NOT_FOUND. A message that was linked to a transfer logged earlier by hand answers that transfer (200) only when the request's type, amount and accounts match it; otherwise 409 CONFLICT with `current` (that transfer). A `transactionId` already used is 409 CONFLICT and the message keeps waiting.",
  request: { params: idParam, body: json(resolveCaptureSchema) },
  responses: { 200: { description: "Created", ...json(anyObject) }, ...errorResponses(400, 401, 403, 404, 409) },
});

const discard = createRoute({
  method: "delete",
  path: "/review/captures/{id}",
  summary: "Remove a message from Review (not a payment). Removing it again is a success",
  request: { params: idParam },
  responses: { 200: { description: "Removed", ...json(z.object({ id: z.string(), status: z.literal("discarded") })) }, ...errorResponses(400, 401, 403, 404) },
});

const router = createRouter<AuthVariables>();
router.use("/review", requireAuth());
router.use("/review/*", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);

const notFound = (what: string) => errorBody(ErrorCode.NOT_FOUND, `That ${what} isn't waiting in Review.`);

export const reviewRoutes = router
  .openapi(inbox, async (c) => c.json(await getInbox(c.env.DB, c.var.user.id), 200))
  .openapi(counts, async (c) => c.json(await reviewCounts(c.env.DB, c.var.user.id), 200))
  .openapi(confirmOne, async (c) => {
    const { id } = c.req.valid("param");
    const row = await confirm(c.env.DB, c.var.user.id, id, c.req.valid("json").remember);
    return row ? c.json({ id, transaction: row as unknown as Record<string, unknown> }, 200) : c.json(notFound("payment"), 404);
  })
  .openapi(unconfirmOne, async (c) => {
    const { id } = c.req.valid("param");
    const row = await unconfirm(c.env.DB, c.var.user.id, id);
    return row ? c.json({ id, transaction: row as unknown as Record<string, unknown> }, 200) : c.json(notFound("payment"), 404);
  })
  .openapi(confirmEvery, async (c) => {
    const ids = await confirmAll(c.env.DB, c.var.user.id);
    return c.json({ confirmed: ids.length, ids }, 200);
  })
  .openapi(resolve, async (c) => {
    const result = await resolveCapture(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"));
    if (result.ok) return c.json(result.value as unknown as Record<string, unknown>, 200);
    if (result.error === "NOT_FOUND") return c.json(notFound("message"), 404);
    if (result.error.kind === "INVALID") return c.json(errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", result.error.issues), 400);
    if (result.error.kind === "ID_TAKEN") return c.json(errorBody(ErrorCode.CONFLICT, "Something went wrong saving this. Please try again."), 409);
    if (result.error.kind === "CONFLICT") return c.json(conflictBody(result.error.current), 409);
    return c.json(notFound("message"), 404);
  })
  .openapi(discard, async (c) => {
    const { id } = c.req.valid("param");
    return (await discardCapture(c.env.DB, c.var.user.id, id)) ? c.json({ id, status: "discarded" as const }, 200) : c.json(notFound("message"), 404);
  });
