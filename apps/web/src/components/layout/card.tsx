import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

const PADDING = {
  none: "",
  /** Row-list cards: the rows bring their own `px-3`. The card is the rows' `@container`, so a wide list shows `ListRow` ledger columns. */
  list: "@container p-2",
  /** Content cards: a stack of children with a gap. */
  content: "flex flex-col gap-3 p-5",
} as const;

/**
 * The one raised surface: `rounded-lg`, `bg-card` and a hairline (flat in both themes, design.md §5). `padding`
 * picks the inside: `content` for a stack of children, `list` for a card of rows, `none` when a table or a
 * divided list runs edge to edge.
 */
export function Card({
  as: Tag = "section",
  padding = "content",
  className,
  ...props
}: ComponentProps<"div"> & { as?: "section" | "div" | "article"; padding?: keyof typeof PADDING }) {
  return <Tag className={cn("min-w-0 rounded-lg bg-card ring-1 ring-line2", PADDING[padding], className)} {...props} />;
}
