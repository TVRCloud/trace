import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { CAPTURE_REASONS, confirmSchema, rereadCapturesSchema, resolveCaptureSchema, syncCapturesSchema } from "@trace/shared/captures";
import { errorBody, errorResponses } from "../../lib/errors";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { log } from "../../lib/telemetry/log";
import { rereadCaptures, syncCaptures } from "../captures/captures.service";
import { confirm, confirmAll, discardCapture, getInbox, resolveCapture, reviewCounts } from "./review.service";

// Captured bank messages and the Review inbox (ADR 0025).

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid() });
const anyObject = z.record(z.string(), z.unknown());

const sync = createRoute({
  method: "post",
  path: "/captures/sync",
  summary: "Send a batch of parsed bank messages from the phone (no message text)",
  request: { body: json(syncCapturesSchema) },
  responses: {
    200: {
      description: "What happened to each: created, queued for Review, or duplicate",
      ...json(z.object({ results: z.array(z.object({ id: z.string(), outcome: z.enum(["created", "queued", "duplicate", "rejected"]), reason: z.string().nullable(), transactionId: z.string().nullable() })) })),
    },
    ...errorResponses(400, 401, 403, 429),
  },
});

const reread = createRoute({
  method: "post",
  path: "/captures/reread",
  summary: "Send a newer parser's reads of messages waiting in Review (no message text)",
  request: { body: json(rereadCapturesSchema) },
  responses: {
    200: {
      description: "What happened to each, in order: created, still queued with the new read, or skipped (nothing changed)",
      ...json(
        z.object({
          results: z.array(
            z.object({ captureId: z.string(), outcome: z.enum(["created", "queued", "skipped"]), reason: z.enum(CAPTURE_REASONS).nullable(), transactionId: z.string().nullable() }),
          ),
        }),
      ),
    },
    ...errorResponses(400, 401, 403, 429),
  },
});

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
  responses: { 200: { description: "Confirmed", ...json(z.object({ id: z.string() })) }, ...errorResponses(400, 401, 403, 404) },
});

const confirmEvery = createRoute({
  method: "post",
  path: "/review/confirm-all",
  summary: "Confirm every captured payment waiting in Review",
  responses: { 200: { description: "How many", ...json(z.object({ confirmed: z.number() })) }, ...errorResponses(401, 403) },
});

const resolve = createRoute({
  method: "post",
  path: "/review/captures/{id}/resolve",
  summary: "Make the transaction for a message that couldn't be matched (a card bill payment as a transfer to the card)",
  description:
    "Expense or income: `categoryId` required, no `toAccountId`. Transfer (a card bill paid from a bank account): `accountId` is the bank, `toAccountId` the credit card (yours, live, not archived, not the same account), no `categoryId`; anything else is 400 VALIDATION_ERROR with `issues`. Sending the same `transactionId` again after it landed answers that transaction (200). A message already resolved with another transaction, removed, or not yours is 404 NOT_FOUND. A `transactionId` already used is 409 CONFLICT and the message keeps waiting.",
  request: { params: idParam, body: json(resolveCaptureSchema) },
  responses: { 200: { description: "Created", ...json(anyObject) }, ...errorResponses(400, 401, 403, 404, 409) },
});

const discard = createRoute({
  method: "delete",
  path: "/review/captures/{id}",
  summary: "Remove a message from Review (not a payment). Removing it again is a success",
  request: { params: idParam },
  responses: { 200: { description: "Removed", ...json(z.object({ id: z.string() })) }, ...errorResponses(400, 401, 403, 404) },
});

const router = createRouter<AuthVariables>();
router.use("/captures/*", requireAuth(), rejectCrossOrigin, limitWrites("sync"));
router.use("/review", requireAuth());
router.use("/review/*", requireAuth(), rejectCrossOrigin, limitWrites("write"));

const notFound = (what: string) => errorBody(ErrorCode.NOT_FOUND, `That ${what} isn't waiting in Review.`);

export const reviewRoutes = router
  .openapi(sync, async (c) => {
    const { items } = c.req.valid("json");
    const results = await syncCaptures(c.env.DB, c.var.user.id, items);
    log("info", "captures.sync", { items: items.length, created: results.filter((r) => r.outcome === "created").length });
    return c.json({ results }, 200);
  })
  // Same per-person bucket as sync: the /captures/* middleware above counts it.
  .openapi(reread, async (c) => c.json({ results: await rereadCaptures(c.env.DB, c.var.user.id, c.req.valid("json").items) }, 200))
  .openapi(inbox, async (c) => c.json(await getInbox(c.env.DB, c.var.user.id), 200))
  .openapi(counts, async (c) => c.json(await reviewCounts(c.env.DB, c.var.user.id), 200))
  .openapi(confirmOne, async (c) => {
    const { id } = c.req.valid("param");
    return (await confirm(c.env.DB, c.var.user.id, id, c.req.valid("json").remember)) ? c.json({ id }, 200) : c.json(notFound("payment"), 404);
  })
  .openapi(confirmEvery, async (c) => c.json({ confirmed: await confirmAll(c.env.DB, c.var.user.id) }, 200))
  .openapi(resolve, async (c) => {
    const result = await resolveCapture(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"));
    if (result.ok) return c.json(result.value as unknown as Record<string, unknown>, 200);
    if (result.error === "NOT_FOUND") return c.json(notFound("message"), 404);
    if (result.error.kind === "INVALID") return c.json(errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", result.error.issues), 400);
    if (result.error.kind === "ID_TAKEN") return c.json(errorBody(ErrorCode.CONFLICT, "Something went wrong saving this. Please try again."), 409);
    return c.json(notFound("message"), 404);
  })
  .openapi(discard, async (c) => {
    const { id } = c.req.valid("param");
    return (await discardCapture(c.env.DB, c.var.user.id, id)) ? c.json({ id }, 200) : c.json(notFound("message"), 404);
  });
