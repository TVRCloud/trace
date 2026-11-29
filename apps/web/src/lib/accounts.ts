import { queryOptions } from "@tanstack/react-query";
import type { Account } from "@trace/shared/accounts";
import { api } from "@/lib/api-client";

// The accounts list (ADR 0024), shared by every feature that shows or picks
// an account. Balances come from the server.

export const accountsQuery = queryOptions({
  queryKey: ["accounts"],
  queryFn: async () => {
    const res = await api.api.accounts.$get();
    if (!res.ok) throw Object.assign(new Error("Your accounts didn't load."), { status: res.status });
    return ((await res.json()) as { accounts: Account[] }).accounts;
  },
});
