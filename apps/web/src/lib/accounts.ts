import { queryOptions } from "@tanstack/react-query";
import type { Account } from "@trace/shared/accounts";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// The accounts list (ADR 0024), shared by every feature that shows or picks
// an account. Balances come from the server.

export const accountsQuery = queryOptions({
  queryKey: ["accounts"],
  queryFn: async () => (await request<{ accounts: Account[] }>(() => api.api.accounts.$get())).accounts,
});
