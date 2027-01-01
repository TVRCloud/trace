/**
 * The accounts summary boxes: two across on a phone (one where two would be under 9.5rem, so a large figure never
 * reaches the edge), a row from `sm`, a column beside net worth from `lg`.
 */
export const SUMMARY_GRID =
  "grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] gap-2 max-sm:[&>*:last-child:nth-child(odd)]:col-span-full sm:grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] sm:gap-4.5 lg:auto-rows-fr lg:grid-cols-1";
