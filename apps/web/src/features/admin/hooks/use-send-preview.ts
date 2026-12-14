import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { sendPreviewQuery } from "../api/admin-dashboard-api";
import type { Audience, Person } from "../utils/announcement";
import { SEARCH_DELAY_MS } from "../utils/search-term";
import { useDebounced } from "./use-debounced";

/**
 * What sending would do right now (who gets it where), asked 250 ms after the audience or the urgent switch stops
 * changing and kept on screen while the next answer loads. Not asked while "Chosen people" has no one chosen.
 */
export function useSendPreview(audience: Audience, people: readonly Person[], urgent: boolean) {
  const ids = useDebounced(people.map((p) => p.id).join(","), SEARCH_DELAY_MS);
  const key = useDebounced(`${audience}|${urgent}`, SEARCH_DELAY_MS);
  const [aud, urg] = key.split("|");
  const userIds = ids ? ids.split(",") : [];
  const enabled = aud === "all" || userIds.length > 0;
  const query = useQuery({
    ...sendPreviewQuery({ audience: aud === "all" ? "all" : "users", urgent: urg === "true", ...(aud === "all" ? {} : { userIds }) }),
    enabled,
    placeholderData: keepPreviousData,
  });
  return {
    preview: enabled ? query.data : undefined,
    pending: enabled && !query.data && !query.isError,
    failed: enabled && query.isError && !query.data,
    refetch: () => void query.refetch(),
    /** The answer on screen is for an earlier choice. */
    stale: aud !== audience || urg !== String(urgent) || ids !== people.map((p) => p.id).join(","),
  };
}
