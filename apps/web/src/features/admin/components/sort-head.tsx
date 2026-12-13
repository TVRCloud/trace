import { ArrowDown, ArrowUp, ChevronsUpDown } from "lucide-react";
import type { ReactNode } from "react";
import { TableHead } from "@/components/ui/table";
import { cn } from "@/lib/utils";
import { type Sort, ariaSort, nextSort } from "../utils/table";

/** A column header that sorts when pressed: a button inside the header cell, with `aria-sort` on the cell. */
export function SortHead<K extends string>({
  sortKey,
  sort,
  onSort,
  children,
  className,
}: {
  sortKey: K;
  sort: Sort<K>;
  onSort: (next: Sort<K>) => void;
  children: ReactNode;
  className?: string;
}) {
  const state = ariaSort(sort, sortKey);
  const Icon = state === "ascending" ? ArrowUp : state === "descending" ? ArrowDown : ChevronsUpDown;
  return (
    <TableHead aria-sort={state} className={cn("px-2", className)}>
      <button
        type="button"
        onClick={() => onSort(nextSort(sort, sortKey))}
        className={cn("-my-1 inline-flex min-h-9 items-center gap-1.5 rounded-md px-2 text-footnote font-semibold outline-none hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40", state !== "none" && "text-ink")}
      >
        {children}
        <Icon className={cn("size-3.5", state === "none" && "text-ink3")} aria-hidden="true" />
      </button>
    </TableHead>
  );
}
