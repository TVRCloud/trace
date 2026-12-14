import { queryOptions } from "@tanstack/react-query";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

type AppReleaseResponse = Awaited<ReturnType<Awaited<ReturnType<typeof api.api.app.update.$get>>["json"]>>;
export type AppRelease = NonNullable<AppReleaseResponse["latest"]>;

/** The newest Android build (public; the API caches GitHub's answer for 5 minutes, so the page keeps it as long). */
export const appReleaseQuery = queryOptions({
  queryKey: ["app", "release"],
  queryFn: async () => (await request<AppReleaseResponse>(() => api.api.app.update.$get())).latest,
  staleTime: 5 * 60_000,
});
