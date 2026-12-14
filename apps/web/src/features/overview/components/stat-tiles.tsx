import { useQuery } from "@tanstack/react-query";
import { type Account } from "@trace/shared/accounts";
import { addDays } from "@trace/shared/dates";
import { formatMoney } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { netWorthOf } from "@trace/shared/net-worth";
import type { MoneyPlan } from "@trace/shared/money-plan";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { netWorthQuery } from "@/lib/accounts";
import { monthName } from "../utils/home-header";
import { netWorthTrend, savedLine, spentTrend } from "../utils/stat-deltas";
import { StatTile, StatTileError, StatTileSkeleton } from "./stat-tile";

const money = (p: number) => formatMoney(p, { whole: true });

export type PlanRead = { data?: MoneyPlan; isPending: boolean; isError: boolean; isFetching: boolean; refetch: () => unknown };

/**
 * Four figures of the month (direction B): Spent (against by now last month), Came in, Saved (against the plan's
 * target) and Net worth (against a month ago). Everything comes from data Home already has, plus the plan (Saved) and
 * the net worth changes (Net worth), each failing on its own tile. Saved is left out when there is no split to save against.
 */
export function StatTiles({ overview, accounts, plan }: { overview: Overview; accounts: Account[]; plan: PlanRead }) {
  const { mask } = useHideBalance();
  const today = overview.today;
  const worth = useQuery(netWorthQuery(addDays(today, -30)));
  const total = netWorthOf(accounts).total;
  const split = plan.data?.split ?? null;
  const spent = spentTrend(overview.month, money);
  const moved = worth.data ? netWorthTrend(worth.data.deltas, money) : null;

  return (
    <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] gap-4.5">
      <StatTile label={`Spent in ${monthName(today)}`} value={mask(money(overview.month.spent))} trend={{ ...spent, text: mask(spent.text) }} goodWhen="down" />
      <StatTile label="Came in" value={mask(money(overview.month.income))} note={`So far in ${monthName(today)}`} />
      {plan.isPending ? (
        <StatTileSkeleton label="Saved" />
      ) : plan.isError && !plan.data ? (
        <StatTileError label="Saved" onRetry={() => void plan.refetch()} retrying={plan.isFetching} />
      ) : split ? (
        <StatTile label="Saved" value={mask(money(split.savings.saved))} note={mask(savedLine(split.savings.saved, split.savings.target, money))} />
      ) : null}
      {worth.isError && !worth.data ? (
        <StatTile label="Net worth" value={mask(money(total))} note="Couldn't check how it moved" />
      ) : (
        <StatTile
          label="Net worth"
          value={mask(money(total))}
          trend={moved ? { ...moved, text: mask(moved.text) } : undefined}
          note={moved ? undefined : "Checking how it moved"}
        />
      )}
    </div>
  );
}

/** The four tiles while Home loads. */
export function StatTilesSkeleton() {
  return (
    <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,12rem),1fr))] gap-4.5">
      {["Spent", "Came in", "Saved", "Net worth"].map((label) => (
        <StatTileSkeleton key={label} label={label} />
      ))}
    </div>
  );
}
