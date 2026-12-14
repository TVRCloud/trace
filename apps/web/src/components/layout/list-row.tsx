import { Link, type LinkProps } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { LedgerCells, MAX_CELLS, WIDE_COLUMNS } from "./list-row-columns";

const TONES = { income: "text-income", expense: "text-expense", ink: "text-ink", muted: "text-ink2" } as const;

export type RowAmount = { text: string; tone?: keyof typeof TONES };

type RowProps = {
  /** The tile at the start: `CategoryToken`, `AccountIcon` or `RowIcon`, all `size-10`. */
  leading: ReactNode;
  title: ReactNode;
  /** The grey line under the title. With `cells` it shows only on a narrow list, so put every fact in it. */
  subtitle?: ReactNode;
  /**
   * Ledger columns (at most 3, the same number in every row of a list): the facts of the subtitle, one per column,
   * between the title and the amount on a wide list (the list's container is 48rem or more, so the list card needs
   * `@container`, which `Card padding="list"` has). Needs an `amount`. On a narrow list the row is as without them.
   */
  cells?: readonly ReactNode[];
  /** Quiet text beside the amount on a wide window and under it on a phone (a day, a note). */
  meta?: ReactNode;
  /** The figure at the end. The row masks it itself while "Hide balance" is on. */
  amount?: RowAmount;
  /** More lines under the subtitle (a usage bar, a body text, "Adds itself"). */
  children?: ReactNode;
  /** A full-width part under the row (a `Meter`). */
  footer?: ReactNode;
  /** After the row, outside the press target: a menu, Skip and Add. */
  trailing?: ReactNode;
  /** `trailing` may drop under the row on a phone (Skip and Add). */
  trailingWraps?: boolean;
  /** The row whose sheet or panel is open. */
  selected?: boolean;
  /** Forced kind; by default `to` makes a link, `onClick` a button, neither a static row. */
  as?: "button" | "link" | "static";
  onClick?: () => void;
  to?: LinkProps["to"];
  search?: LinkProps["search"];
  params?: LinkProps["params"];
  className?: string;
  "aria-label"?: string;
};

/**
 * The one list row (design.md section 8): a `size-10` tile, a title with an optional subtitle, and the amount at the
 * end, in a three-column grid at least `min-h-15` tall. On a wide list `cells` add quiet columns between the title and the amount. A button, a link or static; an interactive row gets the hover
 * tint and the focus ring, and the open one (`selected`) the tint with the ember bar on its edge. Callers wrap it in an
 * `li`. Lists use no dividers: rows are told apart by their hover and their spacing.
 */
export function ListRow({ leading, title, subtitle, cells, meta, amount, children, footer, trailing, trailingWraps = false, selected = false, as, onClick, to, search, params, className, "aria-label": label }: RowProps) {
  const { mask } = useHideBalance();
  const kind = as ?? (to ? "link" : onClick ? "button" : "static");
  const hasEnd = !!amount || !!meta;
  const ledger = hasEnd && cells?.length ? cells.slice(0, MAX_CELLS) : null;
  const classes = cn(
    "grid min-h-15 w-full items-center gap-x-3.5 rounded-md px-3 py-2.5 text-left",
    hasEnd ? "grid-cols-[auto_minmax(0,1fr)_auto]" : "grid-cols-[auto_minmax(0,1fr)]",
    ledger && WIDE_COLUMNS[ledger.length as 1 | 2 | 3],
    kind !== "static" && "outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40",
    selected && "bg-card2 shadow-[inset_0.1875rem_0_0_var(--t-link)]",
    trailing ? "min-w-0 flex-1" : className,
    trailing && trailingWraps && "basis-[min(100%,14rem)]",
  );
  const content = (
    <>
      {leading}
      <span className="min-w-0">
        <span className="block truncate text-subhead">{title}</span>
        {subtitle ? <span className={cn("block truncate text-footnote text-ink2", ledger && "@3xl:hidden")}>{subtitle}</span> : null}
        {children}
      </span>
      {ledger ? <LedgerCells cells={ledger} /> : null}
      {hasEnd ? (
        <span className={cn("flex flex-col-reverse items-end sm:flex-row sm:items-baseline sm:gap-3.5", ledger && "@3xl:justify-end")}>
          {meta ? <span className="text-footnote text-ink2">{meta}</span> : null}
          {amount ? <span className={cn("tabular text-subhead", TONES[amount.tone ?? "ink"])}>{mask(amount.text)}</span> : null}
        </span>
      ) : null}
      {footer ? <span className="col-span-full block pt-2.5">{footer}</span> : null}
    </>
  );
  const current = selected ? ("true" as const) : undefined;
  const row =
    kind === "link" ? (
      <Link to={to} search={search} params={params} aria-current={current} aria-label={label} className={classes}>
        {content}
      </Link>
    ) : kind === "button" ? (
      <button type="button" onClick={onClick} aria-current={current} aria-label={label} className={classes}>
        {content}
      </button>
    ) : (
      <div className={classes}>{content}</div>
    );
  if (!trailing) return row;
  return (
    <div className={cn("flex items-center gap-1", trailingWraps && "flex-wrap gap-y-2", className)}>
      {row}
      {trailing}
    </div>
  );
}
