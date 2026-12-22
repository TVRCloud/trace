import type { Overview } from "@trace/shared/overview";
import { formatWhole } from "@trace/shared/money";
import { shortDay } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { ArrowDownUp, CalendarClock, Download, Target } from "lucide-react";
import { DeltaChip } from "@/components/layout/delta-chip";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import type { PlanRead } from "../types";
import { leftTile } from "../utils/left-tile";
import { percentChange, percentText } from "../utils/percent";
import { FigureTile } from "./figure-tile";
import { LeftTodayTile } from "./left-today-tile";

/**
 * The 2 by 2 tiles beside net worth: Left today (the ember tile), Spent this month, Received and Bills still due.
 * Left today and the money figures come from Home's overview; Bills still due from the month's plan, which says what
 * is still to be paid before the month ends. Each tile that waits on the plan shows its own state; none shows a made-up number.
 */
export function StatGrid({ overview, plan }: { overview: Overview; plan: PlanRead }) {
  const { mask } = useHideBalance();
  const today = overview.today;
  const month = monthName(Number(today.slice(5, 7)));
  const spentChange = percentChange(overview.month.spent, overview.month.previousSpent);
  const bills = plan.data?.bills;
  return (
    <div className="grid grid-cols-2 grid-rows-[repeat(2,1fr)] gap-4">
      <LeftTodayTile tile={overview.plan ? leftTile(overview, overview.plan) : null} />
      <FigureTile
        icon={ArrowDownUp}
        label="Spent this month"
        figure={mask(formatWhole(overview.month.spent))}
        note={overview.month.previousSpent > 0 ? "vs this time last month" : `So far in ${month}`}
        chip={
          spentChange === null || Math.round(spentChange) === 0 ? null : (
            <DeltaChip tone={spentChange < 0 ? "good" : "bad"} direction={spentChange < 0 ? "down" : "up"}>
              {mask(percentText(spentChange))}
            </DeltaChip>
          )
        }
      />
      <FigureTile icon={Download} label="Received" figure={mask(formatWhole(overview.month.income))} note={`So far in ${month}`} />
      {plan.data ? (
        <FigureTile
          icon={CalendarClock}
          label="Bills still due"
          figure={mask(formatWhole(bills?.total ?? 0))}
          note={bills?.items.length ? `before ${shortDay(plan.data.period.end, today, { year: false })}` : "Nothing more this month"}
          chip={bills?.items.length ? <DeltaChip tone="warn">{bills.items.length} due</DeltaChip> : null}
          to="/recurring"
        />
      ) : plan.isError ? (
        <FigureTile icon={CalendarClock} label="Bills still due" figure="" note="" error={() => void plan.refetch()} retrying={plan.isFetching} />
      ) : (
        <FigureTile icon={CalendarClock} label="Bills still due" figure="" note="" loading />
      )}
    </div>
  );
}

/** The tiles while Home loads: the same grid, each tile a bone. */
export function StatGridSkeleton({ className }: { className?: string }) {
  return (
    <div className={cn("grid grid-cols-2 grid-rows-[repeat(2,1fr)] gap-4", className)}>
      {(
        [
          [Target, "Left today"],
          [ArrowDownUp, "Spent this month"],
          [Download, "Received"],
          [CalendarClock, "Bills still due"],
        ] as const
      ).map(([icon, label]) => (
        <FigureTile key={label} icon={icon} label={label} figure="" note="" loading />
      ))}
    </div>
  );
}
