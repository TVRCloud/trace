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

export type NetWorthDeltas = { deltas: { date: string; delta: number }[]; firstDate: string | null };

/** Daily net worth changes after `from` (all when null), for the hero trend. */
export const netWorthQuery = (from: string | null) =>
  queryOptions({
    queryKey: ["accounts", "net-worth", from ?? "all"],
    queryFn: async () => request<NetWorthDeltas>(() => api.api.accounts["net-worth"].$get({ query: from ? { from } : {} })),
  });
