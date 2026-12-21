import { type InfiniteData, type QueryClient, infiniteQueryOptions, queryOptions } from "@tanstack/react-query";
import type { Settings } from "@trace/shared/settings";
import type { CreateTransactionInput, ListTransactionsQuery, Transaction, TransactionPage, UpdateTransactionInput } from "@trace/shared/transactions";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Transactions (issue #20), shared by the list, New entry, Overview and the
// account page.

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
      request<TransactionPage>(() =>
        api.api.transactions.$get({ query: { ...clean(filters), limit: String(limit), ...(pageParam ? { cursor: pageParam } : {}) } }),
      ),
    initialPageParam: "",
    getNextPageParam: (last) => last.nextCursor ?? undefined,
  });

/** One transaction by id (a link that opens one that is not in the loaded pages yet). */
export const transactionQuery = (id: string) =>
  queryOptions({
    queryKey: ["transaction", id],
    queryFn: async () => request<Transaction>(() => api.api.transactions[":id"].$get({ param: { id } })),
  });

export async function createTransaction(input: CreateTransactionInput) {
  return request<Transaction>(() => api.api.transactions.$post({ json: input }), { write: true });
}

/** `base` is the row's updatedAt the edit started from, sent as X-Base-Updated-At: the API answers 409 CONFLICT with `current` when it changed elsewhere. */
export async function updateTransaction(id: string, input: UpdateTransactionInput, base?: number) {
  return request<Transaction>(() => api.api.transactions[":id"].$patch({ param: { id }, json: input }, baseOptions(base)), { write: true });
}

export async function deleteTransaction(id: string) {
  // A repeated delete is a success (the API answers the same), so it retries like any write.
  return request<Transaction | undefined>(() => api.api.transactions[":id"].$delete({ param: { id } }), { write: true });
}

export async function restoreTransaction(id: string) {
  return request<Transaction>(() => api.api.transactions[":id"].restore.$post({ param: { id } }), { write: true });
}

/** Everything a transaction change can move: lists, balances, totals, budgets. */
export const MONEY_KEYS = [["transactions"], ["transaction"], ["accounts"], ["overview"], ["budgets"], ["plan"], ["review"], ["trends"], ["weekly-review"]] as const;

/**
 * Refreshes what a money change moves (performance rule 1). Loaded transaction
 * lists drop to their first page before refetching, so a write costs one list
 * request, not one per page scrolled. The first transaction locks the base
 * currency; that is set in the cache instead of refetching settings.
 * Returns the refetches as one promise: a mutation that returns it from onSuccess stays pending until the data is fresh.
 */
export function refreshMoney(queryClient: QueryClient): Promise<unknown> {
  queryClient.setQueriesData<InfiniteData<TransactionPage, string>>({ queryKey: ["transactions"] }, (data) =>
    data && data.pages.length > 1 ? { pages: data.pages.slice(0, 1), pageParams: data.pageParams.slice(0, 1) } : data,
  );
  queryClient.setQueryData<Settings>(["settings"], (s) => (s && !s.currencyLocked ? { ...s, currencyLocked: true } : s));
  return Promise.all(MONEY_KEYS.map((key) => queryClient.invalidateQueries({ queryKey: [...key] })));
}

/** The transaction from any loaded list page, to show at once while its own request runs (?open=). */
export function cachedTransaction(queryClient: QueryClient, id: string): Transaction | undefined {
  for (const [, data] of queryClient.getQueriesData<InfiniteData<TransactionPage, string>>({ queryKey: ["transactions"] })) {
    const found = data?.pages.flatMap((p) => p.items).find((t) => t.id === id);
    if (found) return found;
  }
  return undefined;
}
