import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { adminUsersQuery } from "../api/admin-api";
import { SEARCH_DELAY_MS, searchTerm } from "../utils/search-term";
import { useDebounced } from "./use-debounced";

export const PEOPLE_RESULTS = 20;

/**
 * The people picker's search. The term is sent 250 ms after typing pauses, and only from 2 characters. The query is
 * keyed by the term, so an answer to an older term can never land on a newer one, and the last answer stays on screen
 * while the next loads: rows never blink out or reshuffle under the pointer.
 */
export function usePeopleSearch(text: string) {
  const term = useDebounced(searchTerm(text), SEARCH_DELAY_MS);
  const query = useQuery({ ...adminUsersQuery(term, undefined, PEOPLE_RESULTS), enabled: term !== "", placeholderData: keepPreviousData });
  const typed = searchTerm(text);
  return {
    term,
    /** Long enough to search at all. */
    ready: typed !== "",
    users: term === "" ? [] : (query.data?.users ?? []),
    total: query.data?.total ?? 0,
    /** Waiting: the pause before sending, or the request itself. */
    searching: typed !== "" && (typed !== term || query.isFetching),
    /** Nothing to show yet for this term (first load, no earlier answer). */
    loading: typed !== "" && !query.data && !query.isError,
    isError: query.isError && !query.data,
    error: query.error,
    refetch: () => void query.refetch(),
    retrying: query.isRefetching,
  };
}

export type PeopleSearch = ReturnType<typeof usePeopleSearch>;
