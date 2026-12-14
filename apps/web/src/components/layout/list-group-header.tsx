import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * The heading of a group of rows inside one card: a day, a bill group, an account type. The title (`h2`, named by `id`
 * for the group's `aria-labelledby`), an optional count, and a quiet `total` at the end (masked by the caller). `className` can pad the end (`pr-15`) so the total lines up with the amounts of rows that have a menu after them.
 * `sticky` keeps it under the top of the window while a long group scrolls past (Transactions, Review).
 */
export function ListGroupHeader({ id, title, count, total, sticky = false, className }: { id?: string; title: string; count?: number; total?: ReactNode; sticky?: boolean; className?: string }) {
  return (
    <div className={cn("flex items-baseline justify-between gap-3 px-3 pt-4 pb-2", sticky && "sticky top-0 z-10 bg-card", className)}>
      <h2 id={id} className="text-footnote font-semibold text-ink2">
        {title}
        {count !== undefined ? <span className="tabular ml-2 font-normal">{count}</span> : null}
      </h2>
      {total ? <span className="tabular text-footnote text-ink2">{total}</span> : null}
    </div>
  );
}
