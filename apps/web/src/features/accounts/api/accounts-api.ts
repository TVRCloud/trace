import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// Accounts API calls (ADR 0024) only this feature makes; create and update are shared (lib/accounts.ts).
// Balances come from the server; the client never adds them up itself, except net worth across the list.

export async function deleteAccount(id: string) {
  return request<{ id: string }>(() => api.api.accounts[":id"].$delete({ param: { id } }), { write: true });
}

export async function reorderAccounts(ids: string[]) {
  return request<{ ids: string[] }>(() => api.api.accounts.order.$put({ json: { ids } }), { write: true });
}
