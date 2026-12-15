import type { ReactNode } from "react";

/** The most secondary columns a row spreads on a wide list. */
export const MAX_CELLS = 3;

/**
 * The wide grid of a row with ledger columns, from the list's container width (`@3xl`, 48rem): tile, title, one
 * `1fr` column per cell, and a fixed amount column so every amount (and the group header's total) ends on the same
 * edge down the list. The classes are written out in full so Tailwind finds them.
 */
export const WIDE_COLUMNS = {
  1: "@3xl:grid-cols-[auto_minmax(12rem,1.4fr)_minmax(8rem,1fr)_11rem]",
  2: "@3xl:grid-cols-[auto_minmax(12rem,1.4fr)_repeat(2,minmax(8rem,1fr))_11rem]",
  3: "@3xl:grid-cols-[auto_minmax(12rem,1.4fr)_repeat(3,minmax(8rem,1fr))_11rem]",
} as const;

/**
 * The dense variant (`dense` on `ListRow`, Transactions): the cells are fixed widths and the title takes the slack, so
 * a wide window gives the payee room instead of gaps between columns. The last cell is the wider "where".
 */
export const DENSE_COLUMNS = {
  1: "@3xl:grid-cols-[auto_minmax(10rem,1fr)_11rem_7rem]",
  2: "@3xl:grid-cols-[auto_minmax(10rem,1fr)_8rem_11rem_7rem]",
  3: "@3xl:grid-cols-[auto_minmax(10rem,1fr)_8rem_8rem_6rem_7rem]",
} as const;

/** Width of the day rail (`ListGroupHeader rail`) beside a dense list's rows. */
export const DAY_RAIL = "@3xl:grid-cols-[7rem_minmax(0,1fr)]";

/** Quiet secondary columns between the title and the amount; they show only when the list is wide. An empty cell keeps its column. */
export function LedgerCells({ cells }: { cells: readonly ReactNode[] }) {
  return cells.slice(0, MAX_CELLS).map((cell, i) => (
    <span key={i} className="hidden min-w-0 truncate text-callout text-ink2 @3xl:block">
      {cell}
    </span>
  ));
}
