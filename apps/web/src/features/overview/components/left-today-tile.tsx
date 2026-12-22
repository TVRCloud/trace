import { Link } from "@tanstack/react-router";
import { ChevronRight, Target } from "lucide-react";
import { DeltaChip } from "@/components/layout/delta-chip";
import { useHideBalance } from "@/hooks/use-hide-balance";
import type { LeftTile } from "../utils/left-tile";

const EMBER = "flex flex-col justify-between gap-3.5 rounded-panel bg-[radial-gradient(120%_100%_at_100%_0%,var(--t-ember-start)_0%,var(--t-hero)_45%,var(--t-ember-end)_100%)] p-4 text-on-hero shadow-[0_1.125rem_2.25rem_color-mix(in_oklab,var(--t-ember-end)_25%,transparent),inset_0_1px_0_color-mix(in_oklab,var(--t-fixed-white)_40%,transparent)] outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * The ember tile: what is left to spend today (or this month when the plan has no per-day figure), with the share left
 * as a chip. Without a plan it invites you to set one up, never a zero. Opens Plan.
 */
export function LeftTodayTile({ tile }: { tile: LeftTile | null }) {
  const { mask } = useHideBalance();
  const icon = (
    <span aria-hidden="true" className="grid size-9 place-items-center rounded-sm bg-fixed-white/30">
      <Target className="size-[1.125rem]" strokeWidth={2} />
    </span>
  );
  if (!tile) {
    return (
      <Link to="/plan" className={EMBER}>
        <span className="flex items-start justify-between">{icon}</span>
        <span>
          <span className="block text-caption2 font-bold">Left today</span>
          <span className="flex items-center gap-1 font-display text-title3 font-extrabold">
            Plan your month
            <ChevronRight className="size-5" aria-hidden="true" />
          </span>
          <span className="block text-caption2 font-semibold">Set your take-home to see it</span>
        </span>
      </Link>
    );
  }
  return (
    <Link to="/plan" aria-label={`${tile.label}: ${mask(tile.figure)}. ${tile.note}`} className={EMBER}>
      <span className="flex items-start justify-between gap-2">
        {icon}
        {tile.percentLeft !== null ? <DeltaChip tone="onEmber">{tile.percentLeft}% left</DeltaChip> : null}
      </span>
      <span>
        <span className="block text-caption2 font-bold">{tile.label}</span>
        <span className="tabular block truncate font-display text-title3 font-extrabold">{mask(tile.figure)}</span>
        <span className="block text-caption2 font-semibold">{mask(tile.note)}</span>
      </span>
    </Link>
  );
}
