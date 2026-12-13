import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useRef, useState } from "react";
import { USERS_PAGE, type AdminUser, adminUsersQuery } from "../api/admin-api";
import { SEARCH_DELAY_MS, normalizeTerm } from "../utils/search-term";
import { type Cursor, type Sort, cursorOf, popCursor, pushCursor, sortRows } from "../utils/table";
import { useDebounced } from "./use-debounced";

export type UserSortKey = "name" | "role" | "joined" | "lastSeen";

function cell(user: AdminUser, key: UserSortKey): string | number | null {
  switch (key) {
    case "name":
      return user.name;
    case "role":
      return user.role;
    case "joined":
      return user.createdAt;
    case "lastSeen":
      return user.lastActiveAt;
  }
}

/**
 * The Users table's state: the search (sent 250 ms after typing pauses), the page (a stack of keyset cursors, since the
 * API continues "before" a join time and id), and the sort (within the page on screen; the API has one order, newest
 * first). The last page stays visible while the next loads, and `pageIndex` always belongs to the rows on screen.
 */
export function useUsersPage() {
  const [text, setText] = useState("");
  const q = useDebounced(normalizeTerm(text), SEARCH_DELAY_MS);
  // The stack belongs to the search it was made for: a new (debounced) search starts at the first page.
  const [paging, setPaging] = useState<{ q: string; stack: readonly Cursor[] }>({ q: "", stack: [] });
  const cursors = paging.q === q ? paging.stack : [];
  const [sort, setSort] = useState<Sort<UserSortKey>>(null);
  const query = useQuery({ ...adminUsersQuery(q, cursors.at(-1)), placeholderData: keepPreviousData });
  const users = query.data ? sortRows(query.data.users, sort, cell) : [];
  const shown = useRef(0);
  if (!query.isPlaceholderData) shown.current = cursors.length;
  const nextCursor = cursorOf(query.data);
  return {
    text,
    setText,
    q,
    sort,
    setSort,
    query,
    users,
    /** The page the rows on screen are from (0 first), not the one still loading. */
    pageIndex: shown.current,
    pageSize: USERS_PAGE,
    hasPrevious: cursors.length > 0,
    hasNext: !!nextCursor,
    next: () => nextCursor && setPaging({ q, stack: pushCursor(cursors, nextCursor) }),
    previous: () => setPaging({ q, stack: popCursor(cursors) }),
  };
}
