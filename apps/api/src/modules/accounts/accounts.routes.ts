import { createRoute, z } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import {
  ACCOUNT_COLORS,
  ACCOUNT_TYPES,
  CARD_NETWORKS,
  createAccountSchema,
  reorderAccountsSchema,
  updateAccountSchema,
} from "@trace/shared/accounts";
import { errorBody, errorResponses } from "../../lib/errors";
import { rejectCrossOrigin } from "../../lib/origin";
import { createRouter } from "../../lib/router";
import { type AuthVariables, requireAuth } from "../../lib/session";
import { log } from "../../lib/telemetry/log";
import {
  type AccountsError,
  createAccount,
  deleteAccount,
  listAccounts,
  netWorthDeltas,
  reorderAccounts,
  updateAccount,
} from "./accounts.service";

// Accounts: where money lives (cash, bank, cards...). Signed in only; every
// query is scoped to the caller. Writes refuse other sites (rejectCrossOrigin).
// Rules and messages come from @trace/shared/accounts, shared with the apps.

const CardSchema = z.object({
  network: z.enum(CARD_NETWORKS).nullable(),
  nameOnCard: z.string().nullable(),
  lastFour: z.string().nullable(),
  creditLimit: z.number().nullable(),
  billDay: z.number().nullable(),
  dueDay: z.number().nullable(),
});

const AccountSchema = z
  .object({
    id: z.string(),
    name: z.string(),
    type: z.enum(ACCOUNT_TYPES),
    openingBalance: z.number().openapi({ description: "Paise" }),
    balance: z.number().openapi({ description: "Paise: opening balance plus transactions. Below 0 means owed" }),
    color: z.enum(ACCOUNT_COLORS).nullable(),
    sortOrder: z.number(),
    archivedAt: z.number().nullable(),
    createdAt: z.number(),
    updatedAt: z.number(),
    hasTransactions: z.boolean(),
    card: CardSchema.nullable(),
    matchDigits: z.array(z.string()),
  })
  .openapi("Account");

const json = <T extends z.ZodType>(schema: T) => ({ content: { "application/json": { schema } } });
const idParam = z.object({ id: z.uuid().openapi({ example: "0195f3a0-0000-7000-8000-000000000000" }) });

const list = createRoute({
  method: "get",
  path: "/accounts",
  summary: "Your accounts, archived ones included, each with its balance",
  responses: {
    200: { description: "Accounts in your order", ...json(z.object({ accounts: z.array(AccountSchema) })) },
    ...errorResponses(401),
  },
});

const create = createRoute({
  method: "post",
  path: "/accounts",
  summary: "Add an account. The app makes the id, so retrying returns the same account",
  request: { body: json(createAccountSchema) },
  responses: {
    201: { description: "Created", ...json(AccountSchema) },
    200: { description: "Already created by an earlier try", ...json(AccountSchema) },
    ...errorResponses(400, 401, 403, 409),
  },
});

const update = createRoute({
  method: "patch",
  path: "/accounts/{id}",
  summary: "Change an account: name, opening balance, colour, card, digits, or archive and restore",
  request: { params: idParam, body: json(updateAccountSchema) },
  responses: {
    200: { description: "Saved", ...json(AccountSchema) },
    ...errorResponses(400, 401, 403, 404),
  },
});

const remove = createRoute({
  method: "delete",
  path: "/accounts/{id}",
  summary: "Delete an account no transaction uses (others are archived instead)",
  request: { params: idParam },
  responses: {
    200: { description: "Deleted", ...json(z.object({ id: z.string() })) },
    ...errorResponses(400, 401, 403, 404, 409),
  },
});

const reorder = createRoute({
  method: "put",
  path: "/accounts/order",
  summary: "Save the order of your accounts",
  request: { body: json(reorderAccountsSchema) },
  responses: {
    200: { description: "Saved", ...json(z.object({ ids: z.array(z.string()) })) },
    ...errorResponses(400, 401, 403),
  },
});

const netWorth = createRoute({
  method: "get",
  path: "/accounts/net-worth",
  summary: "Daily net worth changes, for the trend on the Accounts hero",
  request: {
    query: z.object({
      from: z.iso.date().optional().openapi({ description: "Changes after this local date (YYYY-MM-DD); all when left out" }),
    }),
  },
  responses: {
    200: {
      description: "Days with a change, oldest first, and the first day with any transaction",
      ...json(
        z.object({
          deltas: z.array(z.object({ date: z.string(), delta: z.number() })),
          firstDate: z.string().nullable(),
        }),
      ),
    },
    ...errorResponses(400, 401),
  },
});

const MESSAGES: Record<AccountsError, { status: 404 | 409; code: string; message: string }> = {
  NOT_FOUND: { status: 404, code: ErrorCode.NOT_FOUND, message: "That account doesn't exist or was deleted." },
  LIMIT: { status: 409, code: ErrorCode.LIMIT_REACHED, message: "You've reached 100 accounts. Archive or delete one to add another." },
  ID_TAKEN: { status: 409, code: ErrorCode.CONFLICT, message: "Something went wrong saving this account. Please try again." },
  HAS_TRANSACTIONS: {
    status: 409,
    code: ErrorCode.IN_USE,
    message: "This account has transactions, so it can't be deleted. Archive it instead: its history stays.",
  },
};

const router = createRouter<AuthVariables>();
router.use("/accounts/*", requireAuth(), rejectCrossOrigin);

export const accountsRoutes = router
  .openapi(list, async (c) => c.json({ accounts: await listAccounts(c.env.DB, c.var.user.id) }, 200))
  .openapi(netWorth, async (c) => {
    const { from } = c.req.valid("query");
    return c.json(await netWorthDeltas(c.env.DB, c.var.user.id, from), 200);
  })
  .openapi(create, async (c) => {
    const result = await createAccount(c.env.DB, c.var.user.id, c.req.valid("json"));
    if (!result.ok) {
      const { code, message } = MESSAGES[result.error];
      return c.json(errorBody(code, message), 409);
    }
    if (result.created) log("info", "accounts.create", { type: result.value.type });
    return c.json(result.value, result.created ? 201 : 200);
  })
  .openapi(reorder, async (c) => {
    const { ids } = c.req.valid("json");
    await reorderAccounts(c.env.DB, c.var.user.id, ids);
    return c.json({ ids }, 200);
  })
  .openapi(update, async (c) => {
    const result = await updateAccount(c.env.DB, c.var.user.id, c.req.valid("param").id, c.req.valid("json"));
    if (!result.ok) return c.json(errorBody(ErrorCode.NOT_FOUND, MESSAGES.NOT_FOUND.message), 404);
    return c.json(result.value, 200);
  })
  .openapi(remove, async (c) => {
    const { id } = c.req.valid("param");
    const result = await deleteAccount(c.env.DB, c.var.user.id, id);
    if (!result.ok) {
      const { status, code, message } = MESSAGES[result.error];
      return status === 404 ? c.json(errorBody(code, message), 404) : c.json(errorBody(code, message), 409);
    }
    log("info", "accounts.delete", {});
    return c.json({ id }, 200);
  });
