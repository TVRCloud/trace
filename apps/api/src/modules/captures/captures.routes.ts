import { createRoute, z } from "@hono/zod-openapi";
import { CAPTURE_REASONS } from "@trace/shared/captures";
import { rereadCapturesSchema, syncCapturesSchema } from "@trace/shared/captures-schemas";
import { errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { limitWrites } from "../../lib/rate-limit";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { log } from "../../lib/telemetry/log";
import { rereadCaptures, syncCaptures } from "./captures.service";

// Captured bank messages from the phone (ADR 0025): the sync and reread endpoints. The Review inbox that
// shows them is in modules/review.

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });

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
            z.object({ captureId: z.string(), outcome: z.enum(["created", "queued", "duplicate", "skipped"]), reason: z.enum(CAPTURE_REASONS).nullable(), transactionId: z.string().nullable() }),
          ),
        }),
      ),
    },
    ...errorResponses(400, 401, 403, 429),
  },
});

const router = createRouter<AuthVariables>();
router.use("/captures/*", requireAuth(), rejectCrossOrigin, limitWrites("sync"), idempotent);

export const capturesRoutes = router
  .openapi(sync, async (c) => {
    const { items } = c.req.valid("json");
    const results = await syncCaptures(c.env.DB, c.var.user.id, items);
    log("info", "captures.sync", { items: items.length, created: results.filter((r) => r.outcome === "created").length });
    return c.json({ results }, 200);
  })
  // Same per-person bucket as sync: the /captures/* middleware above counts it.
  .openapi(reread, async (c) => c.json({ results: await rereadCaptures(c.env.DB, c.var.user.id, c.req.valid("json").items) }, 200));
