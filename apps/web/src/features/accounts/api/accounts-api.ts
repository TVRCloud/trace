import { queryOptions } from "@tanstack/react-query";
import type { Account, CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Accounts API calls (ADR 0024). Balances come from the server; the client
// never adds them up itself, except net worth across the list.

export type NetWorthDeltas = { deltas: { date: string; delta: number }[]; firstDate: string | null };

/** Daily net worth changes after `from` (all when null), for the hero trend. */
export const netWorthQuery = (from: string | null) =>
  queryOptions({
    queryKey: ["accounts", "net-worth", from ?? "all"],
    queryFn: async () => request<NetWorthDeltas>(() => api.api.accounts["net-worth"].$get({ query: from ? { from } : {} })),
  });

export async function createAccount(input: CreateAccountInput) {
  return request<Account>(() => api.api.accounts.$post({ json: input }), { write: true });
}

/** `base` is the account's updatedAt the edit started from, sent as X-Base-Updated-At: the API answers 409 CONFLICT with `current` when it changed elsewhere. */
export async function updateAccount(id: string, input: UpdateAccountInput, base?: number) {
  return request<Account>(() => api.api.accounts[":id"].$patch({ param: { id }, json: input }, baseOptions(base)), { write: true });
}

export async function deleteAccount(id: string) {
  return request<{ id: string }>(() => api.api.accounts[":id"].$delete({ param: { id } }), { write: true });
}

export async function reorderAccounts(ids: string[]) {
  return request<{ ids: string[] }>(() => api.api.accounts.order.$put({ json: { ids } }), { write: true });
}
