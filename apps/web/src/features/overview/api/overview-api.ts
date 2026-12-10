import { queryOptions } from "@tanstack/react-query";
import type { Overview } from "@trace/shared/overview";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

/** Everything Overview shows, in one request (issue #21). */
export const overviewQuery = queryOptions({
  queryKey: ["overview"],
  queryFn: async () => request<Overview>(() => api.api.overview.$get()),
});
