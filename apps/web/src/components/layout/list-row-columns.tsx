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

/** Quiet secondary columns between the title and the amount; they show only when the list is wide. An empty cell keeps its column. */
export function LedgerCells({ cells }: { cells: readonly ReactNode[] }) {
  return cells.slice(0, MAX_CELLS).map((cell, i) => (
    <span key={i} className="hidden min-w-0 truncate text-callout text-ink2 @3xl:block">
      {cell}
    </span>
  ));
}
