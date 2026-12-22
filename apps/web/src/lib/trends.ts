import { queryOptions } from "@tanstack/react-query";
import type { Trends } from "@trace/shared/trends";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// Shared by Trends and Home (wave 3a, GET /api/insights/trends). Types come from @trace/shared/trends (pure; the zod schema is API-only); money is paise. Plan owns the month, Trends is the history of months.

export type { Trends, TrendsCategory, TrendsPayee, TrendsPeriod } from "@trace/shared/trends";

export type TrendsMonths = 6 | 12;

/** The trends for the last `months` periods; `period` ("YYYY-MM") picks the one the table and payees show. */
export const trendsQuery = (months: TrendsMonths, period?: string) =>
  queryOptions({
    queryKey: ["trends", months, period ?? "current"],
    queryFn: async () => {
      const m = months === 12 ? "12" : "6";
      return request<Trends>(() => api.api.insights.trends.$get({ query: period ? { months: m, period } : { months: m } }));
    },
  });
