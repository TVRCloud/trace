import { Link, type LinkProps } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

const TONES = {
  default: "text-link",
  /** Only on the Home hero wash. */
  home: "text-hero-home-link",
  /** Only on the Plan hero wash. */
  plan: "text-hero-plan-link",
} as const;

const SIZES = { subhead: "text-subhead", footnote: "text-footnote" } as const;

type Common = {
  tone?: keyof typeof TONES;
  size?: keyof typeof SIZES;
  /** A leading icon (`size-4` is applied). */
  icon?: ReactNode;
  className?: string;
  children: ReactNode;
  /** A button (`onClick`) only: dimmed and inert, for a Retry that is already running. */
  disabled?: boolean;
};
type ToProps = Pick<LinkProps, "to" | "search" | "params" | "resetScroll" | "hash">;

/** The accent as text (design.md §3: link is never a fill): a router link with `to`, or a button with `onClick`. */
export function TextLink({ tone = "default", size = "subhead", icon, className, children, disabled, ...rest }: Common & (({ onClick: () => void } & { [K in keyof ToProps]?: never }) | ({ onClick?: never } & ToProps))) {
  const classes = cn(
    "inline-flex items-center gap-1.5 rounded-sm font-medium outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40 [&_svg]:size-4 [&_svg]:shrink-0",
    TONES[tone],
    SIZES[size],
    className,
  );
  if (rest.onClick) {
    return (
      <button type="button" onClick={rest.onClick} disabled={disabled} className={cn(classes, "disabled:pointer-events-none disabled:opacity-50")}>
        {icon}
        {children}
      </button>
    );
  }
  return (
    <Link to={rest.to} search={rest.search} params={rest.params} resetScroll={rest.resetScroll} hash={rest.hash} className={classes}>
      {icon}
      {children}
    </Link>
  );
}
