import { useQuery } from "@tanstack/react-query";
import { type Account } from "@trace/shared/accounts";
import { addDays } from "@trace/shared/dates";
import { formatWhole } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { netWorthOf } from "@trace/shared/net-worth";
import type { MoneyPlan } from "@trace/shared/money-plan";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { netWorthQuery } from "@/lib/accounts";
import { monthName } from "../utils/home-header";
import { netWorthTrend, savedLine, spentTrend } from "../utils/stat-deltas";

export type PlanRead = { data?: MoneyPlan; isPending: boolean; isError: boolean; isFetching: boolean; refetch: () => unknown };

/**
 * Four figures of the month (direction B): Spent (against this time last month), Received, Saved (against the plan's
 * target) and Net worth (against a month ago). Everything comes from data Home already has, plus the plan (Saved) and
 * the net worth changes (Net worth), each failing on its own tile. Saved is left out when there is no split to save against.
 */
export function StatTiles({ overview, accounts, plan }: { overview: Overview; accounts: Account[]; plan: PlanRead }) {
  const { mask } = useHideBalance();
  const today = overview.today;
  const worth = useQuery(netWorthQuery(addDays(today, -30)));
  const total = netWorthOf(accounts).total;
  const split = plan.data?.split ?? null;
  const spent = spentTrend(overview.month, formatWhole);
  const moved = worth.data ? netWorthTrend(worth.data.deltas, formatWhole) : null;

  return (
    <StatStrip>
      <StatTile label={`Spent in ${monthName(today)}`} value={mask(formatWhole(overview.month.spent))} trend={{ ...spent, text: mask(spent.text) }} goodWhen="down" />
      <StatTile label="Received" value={mask(formatWhole(overview.month.income))} note={`So far in ${monthName(today)}`} />
      {plan.isPending ? (
        <StatTile label="Saved" value="" state="loading" />
      ) : plan.isError && !plan.data ? (
        <StatTile label="Saved" value="" state="error" onRetry={() => void plan.refetch()} retrying={plan.isFetching} />
      ) : split ? (
        <StatTile label="Saved" value={mask(formatWhole(split.savings.saved))} note={mask(savedLine(split.savings.saved, split.savings.target, formatWhole))} />
      ) : null}
      {worth.isError && !worth.data ? (
        <StatTile label="Net worth" value={mask(formatWhole(total))} note="Couldn't check how it moved" />
      ) : (
        <StatTile
          label="Net worth"
          value={mask(formatWhole(total))}
          trend={moved ? { ...moved, text: mask(moved.text) } : undefined}
          note={moved ? undefined : "Checking how it moved"}
        />
      )}
    </StatStrip>
  );
}

/** The four tiles while Home loads. */
export function StatTilesSkeleton() {
  return (
    <StatStrip>
      {["Spent", "Received", "Saved", "Net worth"].map((label) => (
        <StatTile key={label} label={label} value="" state="loading" />
      ))}
    </StatStrip>
  );
}
