export type SortDirection = "asc" | "desc";
export type Sort<K extends string> = { key: K; direction: SortDirection } | null;

/** A header click: a new column sorts ascending, the same column flips, a third click on a descending column clears it. */
export function nextSort<K extends string>(current: Sort<K>, key: K): Sort<K> {
  if (!current || current.key !== key) return { key, direction: "asc" };
  return current.direction === "asc" ? { key, direction: "desc" } : null;
}

type Cell = string | number | null | undefined;

/**
 * The rows in sort order (a copy; no sort returns the same array). Text compares without regard to case and accents;
 * a missing value ("never active") always goes last, whichever way it is sorted.
 */
export function sortRows<T, K extends string>(rows: readonly T[], sort: Sort<K>, value: (row: T, key: K) => Cell): readonly T[] {
  if (!sort) return rows;
  const sign = sort.direction === "asc" ? 1 : -1;
  return [...rows].sort((a, b) => {
    const x = value(a, sort.key);
    const y = value(b, sort.key);
    const xNone = x === null || x === undefined;
    const yNone = y === null || y === undefined;
    if (xNone || yNone) return xNone === yNone ? 0 : xNone ? 1 : -1;
    if (typeof x === "number" && typeof y === "number") return (x - y) * sign;
    return String(x).localeCompare(String(y), "en", { sensitivity: "base" }) * sign;
  });
}

/** The `aria-sort` word for a header. */
export function ariaSort<K extends string>(sort: Sort<K>, key: K): "ascending" | "descending" | "none" {
  if (!sort || sort.key !== key) return "none";
  return sort.direction === "asc" ? "ascending" : "descending";
}

/** "26 to 50 of 213", for the page at `pageIndex` (0 first) holding `shown` rows. Empty when there are none. */
export function rangeText(pageIndex: number, pageSize: number, shown: number, total: number): string {
  if (shown === 0 || total === 0) return "";
  const from = pageIndex * pageSize + 1;
  const to = from + shown - 1;
  const fmt = (n: number) => n.toLocaleString("en-IN");
  return `${fmt(from)} to ${fmt(to)} of ${fmt(total)}`;
}

/** Where the next page starts: the API continues "before" a (time, id) pair, so rows with the same time are never skipped or repeated. */
export type Cursor = { before: number; id: string };

/**
 * Keyset paging as a stack of cursors: going forward pushes the cursor of the next page and going back pops it. Page 0
 * has no cursor.
 */
export function pushCursor<T>(stack: readonly T[], next: T): readonly T[] {
  return [...stack, next];
}
export function popCursor<T>(stack: readonly T[]): readonly T[] {
  return stack.slice(0, -1);
}

/** The cursor to continue from, or undefined when there is no next page. */
export function cursorOf(page: { nextBefore: number | null; nextBeforeId: string | null } | undefined): Cursor | undefined {
  return page && page.nextBefore !== null && page.nextBeforeId !== null ? { before: page.nextBefore, id: page.nextBeforeId } : undefined;
}
