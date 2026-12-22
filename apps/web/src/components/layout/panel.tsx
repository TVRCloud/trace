import type { ComponentProps, ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * Home's one raised surface (Home redesign): a squircle `panel` (28 px corners from the tokens, a hairline and a top
 * highlight) with 1.25rem inside. `tint` adds the soft ember glow in the corner that the net worth and accounts panels
 * carry. Use `Card` for the other pages until they are redesigned.
 */
export function Panel({ as: Tag = "section", tint = false, className, ...props }: ComponentProps<"div"> & { as?: "section" | "div" | "article"; tint?: boolean }) {
  return <Tag className={cn("panel min-w-0 p-5", tint && "bg-[radial-gradient(90%_70%_at_100%_0%,var(--t-page-glow)_0%,var(--t-card)_70%)]", className)} {...props} />;
}

/** A panel's top line: the title (h2 in Bricolage, named by `id`), an optional count pill and one action at the end. */
export function PanelHeader({ id, title, subtitle, count, action }: { id?: string; title: string; subtitle?: ReactNode; count?: ReactNode; action?: ReactNode }) {
  return (
    <div className="flex items-start justify-between gap-3">
      <div className="min-w-0">
        <h2 id={id} className="flex items-center gap-2 font-display text-subhead font-extrabold text-ink">
          {title}
          {count !== undefined && count !== null ? <span className="tabular rounded-full bg-card2 px-2 py-0.5 font-sans text-caption2 font-bold text-ink2">{count}</span> : null}
        </h2>
        {subtitle ? <p className="mt-0.5 text-caption2 text-ink2">{subtitle}</p> : null}
      </div>
      {action ? <div className="shrink-0">{action}</div> : null}
    </div>
  );
}

/** The small round-cornered tile that holds an icon (36 px): a `card2` square with a hairline. */
export function IconTile({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <span aria-hidden="true" className={cn("grid size-9 shrink-0 place-items-center rounded-sm bg-card2 text-ink2 ring-1 ring-line2 [&_svg]:size-[1.125rem]", className)}>
      {children}
    </span>
  );
}
