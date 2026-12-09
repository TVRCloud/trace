import { queryOptions } from "@tanstack/react-query";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { api } from "@/lib/api-client";

/** The review of one week (issue #42); no `week` means the running week. */
export const weeklyReviewQuery = (week?: string) =>
  queryOptions({
    queryKey: ["weekly-review", week ?? "current"],
    queryFn: async () => {
      const res = await api.api.insights.weekly.$get({ query: week ? { week } : {} });
      if (!res.ok) throw Object.assign(new Error("Your weekly review didn't load."), { status: res.status });
      return (await res.json()) as unknown as WeeklyReview;
    },
  });
