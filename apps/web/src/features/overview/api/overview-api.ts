import { queryOptions } from "@tanstack/react-query";
import type { Overview } from "@trace/shared/overview";
import { api } from "@/lib/api-client";

/** Everything Overview shows, in one request (issue #21). */
export const overviewQuery = queryOptions({
  queryKey: ["overview"],
  queryFn: async () => {
    const res = await api.api.overview.$get();
    if (!res.ok) throw Object.assign(new Error("Your overview didn't load."), { status: res.status });
    return (await res.json()) as unknown as Overview;
  },
});
