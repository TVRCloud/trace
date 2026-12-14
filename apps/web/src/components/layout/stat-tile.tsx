import { Link, type LinkProps } from "@tanstack/react-router";
import { ArrowDown, ArrowUp, type LucideIcon, Minus } from "lucide-react";
import { Card } from "@/components/layout/card";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { TextLink } from "@/components/ui/text-link";
import { cn } from "@/lib/utils";

export type StatTrend = { direction: "up" | "down" | "flat"; text: string };

const TONES = { ink: "text-ink", expense: "text-expense", income: "text-income" } as const;

/** A move the person wants (spending down, net worth up) reads in the income colour, the other way in the expense colour; the arrow and the words always say it too. */
function TrendLine({ trend, goodWhen }: { trend: StatTrend; goodWhen: "up" | "down" }) {
  const Icon = trend.direction === "up" ? ArrowUp : trend.direction === "down" ? ArrowDown : Minus;
  const tone = trend.direction === "flat" ? "text-ink2" : trend.direction === goodWhen ? "text-income" : "text-expense";
  return (
    <p className={cn("tabular flex items-center gap-1 text-footnote", tone)}>
      <Icon className="size-3.5 shrink-0" strokeWidth={2.4} aria-hidden="true" />
      <span className="min-w-0">{trend.text}</span>
    </p>
  );
}

type Props = {
  label: string;
  icon?: LucideIcon;
  /** The figure, already formatted (and masked, if it is money). */
  value: string;
  /** One line saying what the figure counts. */
  note?: string;
  /** A move against an earlier figure; shown instead of `note`. */
  trend?: StatTrend;
  /** Which way the trend is good news. */
  goodWhen?: "up" | "down";
  tone?: keyof typeof TONES;
  /** Where the figure comes from or where to act: the note becomes the link, and the whole tile is its target. */
  to?: LinkProps["to"];
  /** Search for the link (the Messages tab to open). */
  search?: { tab: "queue" };
  /** `loading` is the tile's shape in bars, `error` says so with Retry; never a zero standing in for a missing number. */
  state?: "ready" | "loading" | "error";
  onRetry?: () => void;
  retrying?: boolean;
  /** `compact` is for three tiles across a phone. */
  density?: "default" | "compact";
  className?: string;
};

/**
 * One figure: a small label with an optional icon, the figure in Bricolage (tabular), and one line saying what it
 * counts (design.md section 8). Loading is the same height as ready (the figure and the line are transparent text
 * cut into bars), so the page never shifts when it arrives.
 */
export function StatTile({ label, icon: Icon, value, note, trend, goodWhen = "up", tone = "ink", to, search, state = "ready", onRetry, retrying = false, density = "default", className }: Props) {
  const compact = density === "compact";
  const frame = cn("flex flex-col justify-center", compact ? "gap-1 p-3 sm:gap-1.5 sm:p-5" : "gap-1.5 p-5", className);
  const figure = cn("tabular font-display", compact ? "text-title3 sm:text-title1" : "text-title1");
  const line = cn("text-footnote text-ink2", compact && "text-caption sm:text-footnote");
  const head = (
    <p className="flex items-center gap-2 text-footnote text-ink2">
      {Icon ? <Icon className="size-4 shrink-0" aria-hidden="true" /> : null}
      {label}
    </p>
  );

  if (state === "error") {
    return (
      <Card as="div" padding="none" role="alert" className={frame}>
        {head}
        <p className="text-body-sm text-ink">Couldn't load this.</p>
        {onRetry ? (
          <TextLink onClick={onRetry} disabled={retrying} className="w-fit">
            Retry
          </TextLink>
        ) : null}
      </Card>
    );
  }
  if (state === "loading") {
    return (
      <Card as="div" padding="none" aria-busy="true" className={frame}>
        {head}
        <span className="sr-only" role="status">
          Loading {label.toLowerCase()}
        </span>
        <p className={figure}>
          <SkeletonText>₹00,000</SkeletonText>
        </p>
        <p className={line}>
          <SkeletonText>₹2,140 less than by now last month</SkeletonText>
        </p>
      </Card>
    );
  }
  return (
    <Card as="div" padding="none" className={cn(frame, "relative", to && "transition-colors focus-within:ring-3 focus-within:ring-ring/40 hover:bg-card2/60")}>
      {head}
      <p className={cn(figure, TONES[tone])}>{value}</p>
      {trend ? (
        <TrendLine trend={trend} goodWhen={goodWhen} />
      ) : note && to ? (
        <Link to={to} {...(search ? { search } : {})} className={cn(line, "outline-none after:absolute after:inset-0 after:rounded-lg focus-visible:underline")}>
          {note}
        </Link>
      ) : note ? (
        <p className={cn(line, "tabular")}>{note}</p>
      ) : null}
    </Card>
  );
}
