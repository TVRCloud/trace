import { Link } from "@tanstack/react-router";
import { formatWhole } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { RotateCcw, Gauge } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { DeltaChip } from "@/components/layout/delta-chip";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { METER_SEGMENTS, meter, resetText } from "../utils/limit-meter";

const TONE = { quiet: "quiet", warn: "warn", bad: "bad" } as const;

/**
 * "Weekly spending limit": spent so far this week against the limit set in Change my plan, as a 40 segment meter with the
 * share used and when the week resets. With no limit set it invites you to set one (Change my plan), never a made-up figure.
 */
export function WeeklyLimitCard({ overview }: { overview: Overview }) {
  const { mask } = useHideBalance();
  const weekly = overview.limits.weekly;
  if (!weekly) {
    return (
      <Panel as="article" aria-labelledby="home-weekly">
        <PanelHeader id="home-weekly" title="Weekly spending limit" />
        <div className="mt-2">
          <EmptyState
            layout="bare"
            icon={Gauge}
            title="No weekly limit"
            body="Choose how much you want to spend in a week and watch it fill here."
            action={
              <Button asChild size="sm" variant="outline">
                <Link to="/plan" search={{ setup: "weekly" }}>
                  Set a limit
                </Link>
              </Button>
            }
          />
        </div>
      </Panel>
    );
  }
  const m = meter(weekly.spent, weekly.limit);
  return (
    <Panel as="article" aria-labelledby="home-weekly">
      <PanelHeader
        id="home-weekly"
        title="Weekly spending limit"
        action={
          <span className="flex items-center gap-1.5 text-caption2 font-semibold text-ink2">
            <RotateCcw className="size-3" aria-hidden="true" />
            {resetText(overview.week.from, overview.today)}
          </span>
        }
      />
      <div className="mt-3.5 flex flex-wrap items-baseline justify-between gap-2">
        <p>
          <span className="tabular font-display text-title2 font-extrabold text-ink">{mask(formatWhole(weekly.spent))}</span>
          <span className="text-footnote font-semibold text-ink2"> spent of {mask(formatWhole(weekly.limit))}</span>
        </p>
        <DeltaChip tone={TONE[m.tone]}>{m.over ? `${m.percent}% used, over` : `${m.percent}% used`}</DeltaChip>
      </div>
      <div role="img" aria-label={`${m.percent}% of the weekly limit used`} className="mt-3.5 flex h-[1.625rem] gap-[0.1875rem]">
        {Array.from({ length: METER_SEGMENTS }, (_, i) => (
          <span key={i} className={cn("flex-1 rounded-[0.125rem]", i >= m.filled ? "bg-card2" : m.over ? "bg-expense" : i < m.lightFilled ? "bg-ember-start" : "bg-hero")} />
        ))}
      </div>
    </Panel>
  );
}
