import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import { TRANSACTION_TYPES } from "@trace/shared/transactions";
import { createTransactionSchema, listTransactionsSchema, updateTransactionSchema } from "@trace/shared/transactions-schemas";
import { errorBody, errorResponses } from "../../lib/errors";
import { idempotent } from "../../lib/idempotency";
import { rejectCrossOrigin } from "../../lib/origin";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { limitWrites } from "../../lib/rate-limit";
import { BASE_HEADER, badBaseBody, baseHeaderDoc, conflictBody, conflictResponse, parseBase } from "../../lib/saves";
import { log } from "../../lib/telemetry/log";
import { type TxError, createTransaction, deleteTransaction, getTransaction, listTransactions, updateTransaction } from "./transactions.service";

// Transactions (issue #20): add, edit, list, delete with Undo.

const TransactionSchema = z
  .object({
    id: z.string(),
    type: z.enum(TRANSACTION_TYPES),
    amount: z.number().openapi({ description: "Paise, always above 0" }),
    accountId: z.string(),
    toAccountId: z.string().nullable(),
    categoryId: z.string().nullable(),
    occurredAt: z.number(),
    localDate: z.string(),
    payee: z.string().nullable(),
    note: z.string().nullable(),
    source: z.string(),
    reviewStatus: z.enum(["unreviewed", "confirmed"]).nullable(),
    createdAt: z.number(),
    updatedAt: z.number(),
  })
  .openapi("Transaction");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid() });

const list = createRoute({
  method: "get",
  path: "/transactions",
  summary: "Transactions newest first, one page at a time (keyset cursor)",
  request: { query: listTransactionsSchema },
  responses: {
    200: { description: "A page", ...json(z.object({ items: z.array(TransactionSchema), nextCursor: z.string().nullable() })) },
    ...errorResponses(400, 401),
  },
});

const get = createRoute({
  method: "get",
  path: "/transactions/{id}",
  summary: "One transaction",
  request: { params: idParam },
  responses: { 200: { description: "The transaction", ...json(TransactionSchema) }, ...errorResponses(400, 401, 404) },
});

const create = createRoute({
  method: "post",
  path: "/transactions",
  summary: "Add an expense, income or transfer. The app makes the id, so retrying returns the same row",
  request: { body: json(createTransactionSchema) },
  responses: {
    201: { description: "Created", ...json(TransactionSchema) },
    200: { description: "Already created by an earlier try", ...json(TransactionSchema) },
    ...errorResponses(400, 401, 403, 409, 429),
  },
});

const update = createRoute({
  method: "patch",
  path: "/transactions/{id}",
  summary: "Change any field: amount, type, accounts, category, date, payee, note",
  description: baseHeaderDoc,
  request: { params: idParam, body: json(updateTransactionSchema) },
  responses: {
    200: { description: "Saved", ...json(TransactionSchema) },
    ...errorResponses(400, 401, 403, 404, 429),
    ...conflictResponse(TransactionSchema),
  },
});

const remove = createRoute({
  method: "delete",
  path: "/transactions/{id}",
  summary: "Delete (soft: Undo restores it). Deleting it again returns it as it is",
  request: { params: idParam },
  responses: { 200: { description: "Deleted", ...json(TransactionSchema) }, ...errorResponses(400, 401, 403, 404, 429) },
});

const restore = createRoute({
  method: "post",
  path: "/transactions/{id}/restore",
  summary: "Undo a delete. Restoring a live one returns it as it is",
  request: { params: idParam },
  responses: { 200: { description: "Restored", ...json(TransactionSchema) }, ...errorResponses(400, 401, 403, 404, 429) },
});

function failure(error: TxError) {
  if (error.kind === "NOT_FOUND") return { status: 404 as const, body: errorBody(ErrorCode.NOT_FOUND, "That transaction doesn't exist or was deleted.") };
  if (error.kind === "ID_TAKEN") return { status: 409 as const, body: errorBody(ErrorCode.CONFLICT, "Something went wrong saving this. Please try again.") };
  if (error.kind === "CONFLICT") return { status: 409 as const, body: conflictBody(error.current) };
  return { status: 400 as const, body: errorBody(ErrorCode.VALIDATION_ERROR, "Some details are missing or not valid.", error.issues) };
}

const router = createRouter<AuthVariables>();
router.use("/transactions", requireAuth(), rejectCrossOrigin);
// "/transactions/*" also matches "/transactions": the limiter goes here only, so a write counts once.
router.use("/transactions/*", requireAuth(), rejectCrossOrigin, limitWrites("write"), idempotent);

export const transactionsRoutes = router
  .openapi(list, async (c) => c.json(await listTransactions(c.env.DB, c.var.user.id, c.req.valid("query")), 200))
  .openapi(get, async (c) => {
    const t = await getTransaction(c.env.DB, c.var.user.id, c.req.valid("param").id);
    return t ? c.json(t, 200) : c.json(errorBody(ErrorCode.NOT_FOUND, "That transaction doesn't exist or was deleted."), 404);
  })
  .openapi(create, async (c) => {
    const result = await createTransaction(c.env.DB, c.var.user.id, c.req.valid("json"));
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 400 ? c.json(f.body, 400) : c.json(f.body, 409);
    }
    if (result.created) log("info", "transactions.create", { type: result.value.type });
    return c.json(result.value, result.created ? 201 : 200);
  })
  .openapi(update, async (c) => {
    const base = parseBase(c.req.header(BASE_HEADER));
    if (base === null) return c.json(badBaseBody, 400);
    const result = await updateTransaction(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"), base);
    if (!result.ok) {
      const f = failure(result.error);
      return f.status === 400 ? c.json(f.body, 400) : f.status === 409 ? c.json(f.body, 409) : c.json(f.body, 404);
    }
    return c.json(result.value, 200);
  })
  .openapi(remove, async (c) => {
    const result = await deleteTransaction(c.env.DB, c.var.user.id, c.req.valid("param").id);
    return result.ok ? c.json(result.value, 200) : c.json(failure(result.error).body, 404);
  })
  .openapi(restore, async (c) => {
    const result = await deleteTransaction(c.env.DB, c.var.user.id, c.req.valid("param").id, true);
    return result.ok ? c.json(result.value, 200) : c.json(failure(result.error).body, 404);
  });
