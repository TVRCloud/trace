import { queryOptions } from "@tanstack/react-query";
import { api } from "@/lib/api-client";

/** How many wait in Review: the Transactions nudge and badges. */
export const reviewCountsQuery = queryOptions({
  queryKey: ["review", "counts"],
  queryFn: async () => {
    const res = await api.api.review.counts.$get();
    if (!res.ok) throw Object.assign(new Error("Couldn't count Review."), { status: res.status });
    return (await res.json()) as { needsReview: number; couldntMatch: number };
  },
  staleTime: 2 * 60_000,
});
