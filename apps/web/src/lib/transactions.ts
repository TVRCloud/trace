import { infiniteQueryOptions, queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { CreateTransactionInput, ListTransactionsQuery, Transaction, TransactionPage, UpdateTransactionInput } from "@trace/shared/transactions";
import { api } from "@/lib/api-client";

// Transactions (issue #20), shared by the list, New entry, Overview and the
// account page.

export class TransactionError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly issues: { path: string; message: string }[] = [],
  ) {
    super(message);
  }
}

async function ok<T>(res: { ok: boolean; json(): Promise<unknown> }): Promise<T> {
  const body: unknown = await res.json().catch(() => null);
  if (res.ok) return body as T;
  if (isApiErrorBody(body)) throw new TransactionError(body.code, body.message, body.issues);
  throw new TransactionError("INTERNAL_ERROR", "Something went wrong. Try again.");
}

export type TransactionFilters = Omit<ListTransactionsQuery, "cursor" | "limit">;

/** Drops empty filters so they don't end up in the URL or the cache key. */
function clean(filters: TransactionFilters): Record<string, string> {
  return Object.fromEntries(Object.entries(filters).filter(([, v]) => v !== undefined && v !== "")) as Record<string, string>;
}

/** Pages of transactions, newest first; `fetchNextPage` loads the next by cursor. */
export const transactionsQuery = (filters: TransactionFilters = {}, limit = 30) =>
  infiniteQueryOptions({
    queryKey: ["transactions", clean(filters), limit],
    queryFn: async ({ pageParam }) =>
      ok<TransactionPage>(
        await api.api.transactions.$get({ query: { ...clean(filters), limit: String(limit), ...(pageParam ? { cursor: pageParam } : {}) } }),
      ),
    initialPageParam: "",
    getNextPageParam: (last) => last.nextCursor ?? undefined,
  });

/** One transaction by id (a link that opens one that is not in the loaded pages yet). */
export const transactionQuery = (id: string) =>
  queryOptions({
    queryKey: ["transaction", id],
    queryFn: async () => ok<Transaction>(await api.api.transactions[":id"].$get({ param: { id } })),
  });

export async function createTransaction(input: CreateTransactionInput) {
  return ok<Transaction>(await api.api.transactions.$post({ json: input }));
}

export async function updateTransaction(id: string, input: UpdateTransactionInput) {
  return ok<Transaction>(await api.api.transactions[":id"].$patch({ param: { id }, json: input }));
}

export async function deleteTransaction(id: string) {
  return ok<Transaction>(await api.api.transactions[":id"].$delete({ param: { id } }));
}

export async function restoreTransaction(id: string) {
  return ok<Transaction>(await api.api.transactions[":id"].restore.$post({ param: { id } }));
}

/** Everything a transaction change can move: lists, balances, totals, budgets. */
export const MONEY_KEYS = [["transactions"], ["transaction"], ["accounts"], ["overview"], ["budgets"], ["settings"]] as const;

export async function getTransaction(id: string) {
  return ok<Transaction>(await api.api.transactions[":id"].$get({ param: { id } }));
}
