import { queryOptions } from "@tanstack/react-query";
import type { WeeklyReview } from "@trace/shared/weekly-review";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

/** The review of one week (issue #42); no `week` means the running week. */
export const weeklyReviewQuery = (week?: string) =>
  queryOptions({
    queryKey: ["weekly-review", week ?? "current"],
    queryFn: async () => request<WeeklyReview>(() => api.api.insights.weekly.$get({ query: week ? { week } : {} })),
  });
