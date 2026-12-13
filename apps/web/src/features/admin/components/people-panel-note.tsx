import { CardError } from "@/components/feedback/card-error";
import { Skeleton } from "@/components/ui/skeleton";
import { ApiError } from "@/lib/api-error";
import type { PeopleSearch } from "../hooks/use-people-search";
import { MAX_PEOPLE } from "../utils/announcement";
import { SEARCH_MIN } from "../utils/search-term";

/** Under the rows: why there are none, that it's loading, that the search isn't allowed, or that the list is full. One line, never a layout jump. */
export function PeoplePanelNote({ search, full }: { search: PeopleSearch; full: boolean }) {
  if (!search.ready) {
    return <p className="px-4 py-4 text-center text-footnote text-ink2">Type at least {SEARCH_MIN} letters of a name or email.</p>;
  }
  if (search.isError) {
    if (search.error instanceof ApiError && search.error.status === 403) {
      return (
        <p role="alert" className="px-4 py-5 text-center text-footnote text-ink2">
          You can't search people. Ask the owner for permission to see the user list.
        </p>
      );
    }
    return <CardError error={search.error} what="search people" onRetry={search.refetch} retrying={search.retrying} className="m-2" />;
  }
  if (search.loading) {
    return (
      <div role="status" aria-label="Searching" className="grid gap-1 p-2">
        {[0, 1, 2].map((i) => (
          <div key={i} className="flex h-12 items-center gap-3 px-3" aria-hidden="true">
            <Skeleton className="size-9 rounded-full" />
            <Skeleton className="h-3.5 w-2/5" />
          </div>
        ))}
      </div>
    );
  }
  if (search.users.length === 0 && !search.searching) {
    return (
      <p role="status" className="px-4 py-5 text-center text-footnote text-ink2">
        No one matches “{search.term}”. Try part of a name or email.
      </p>
    );
  }
  if (full) return <p className="border-t border-line2 px-4 py-2.5 text-center text-footnote text-ink2">That's the most you can send to at once ({MAX_PEOPLE}).</p>;
  if (search.total > search.users.length) {
    return <p className="border-t border-line2 px-4 py-2.5 text-center text-footnote text-ink2">Showing the first {search.users.length} of {search.total}. Type more to narrow it.</p>;
  }
  return null;
}
