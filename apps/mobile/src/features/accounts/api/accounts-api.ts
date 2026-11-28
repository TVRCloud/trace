import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { Account, CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import { api } from "@/lib/api-client";

// Accounts API calls (ADR 0024). Balances come from the server; the client
// never adds them up itself, except net worth across the list.

/** A non-2xx answer, with the code so the UI can react (IN_USE: archive instead). */
export class AccountsApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly issues: { path: string; message: string }[] = [],
  ) {
    super(message);
  }
}

/** What `ok` reads from a response; React Native's FormData typing differs from the DOM's, so not `Response`. */
type JsonResponse = { ok: boolean; status: number; json(): Promise<unknown> };

async function ok<T>(res: JsonResponse): Promise<T> {
  if (res.ok) return (await res.json()) as T;
  const body: unknown = await res.json().catch(() => null);
  if (isApiErrorBody(body)) throw new AccountsApiError(res.status, body.code, body.message, body.issues);
  throw new AccountsApiError(res.status, "INTERNAL_ERROR", "Something went wrong. Try again.");
}

export const accountsQuery = queryOptions({
  queryKey: ["accounts"],
  queryFn: async () => (await ok<{ accounts: Account[] }>(await api.api.accounts.$get())).accounts,
});

export type NetWorthDeltas = { deltas: { date: string; delta: number }[]; firstDate: string | null };

/** Daily net worth changes after `from` (all when null), for the hero trend. */
export const netWorthQuery = (from: string | null) =>
  queryOptions({
    queryKey: ["accounts", "net-worth", from ?? "all"],
    queryFn: async () =>
      ok<NetWorthDeltas>(await api.api.accounts["net-worth"].$get({ query: from ? { from } : {} })),
  });

export async function createAccount(input: CreateAccountInput) {
  return ok<Account>(await api.api.accounts.$post({ json: input }));
}

export async function updateAccount(id: string, input: UpdateAccountInput) {
  return ok<Account>(await api.api.accounts[":id"].$patch({ param: { id }, json: input }));
}

export async function deleteAccount(id: string) {
  return ok<{ id: string }>(await api.api.accounts[":id"].$delete({ param: { id } }));
}

export async function reorderAccounts(ids: string[]) {
  return ok<{ ids: string[] }>(await api.api.accounts.order.$put({ json: { ids } }));
}
