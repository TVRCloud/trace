import { useQuery, type UseQueryResult } from "@tanstack/react-query";
import { Link, useNavigate } from "@tanstack/react-router";
import { type Account, creditLines } from "@trace/shared/accounts";
import { currencySymbol, formatWhole } from "@trace/shared/money";
import { netWorthOf, netWorthSeries } from "@trace/shared/net-worth";
import { ArrowLeftRight, ChevronRight, Eye, EyeOff, Plus, Receipt } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";
import { DeltaChip } from "@/components/layout/delta-chip";
import { Panel } from "@/components/layout/panel";
import { ActionMenu } from "@/components/ui/action-menu";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON, WELL_BUTTON } from "@/components/ui/ember-button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import type { NetWorthDeltas } from "@/lib/accounts";
import { settingsQuery } from "@/lib/settings";
import { netWorthMove } from "../utils/sparkline";
import { percentText } from "../utils/percent";
import { NetWorthAccountTile } from "./net-worth-account-tile";
import { NetWorthSparkline } from "./net-worth-sparkline";

/**
 * Home's first panel (Home redesign): net worth (the eye hides every figure, the pill is the base currency), its trend
 * over the last month with the move as a chip, the main actions, and the first three accounts. The trend and the chip
 * come from the account changes request; without it the figure and accounts still show. `accounts` are the live ones.
 */
export function NetWorthCard({ accounts, today, from, worth }: { accounts: Account[]; today: string; from: string; worth: UseQueryResult<NetWorthDeltas> }) {
  const { hidden, toggle, mask } = useHideBalance();
  const { openNewEntry } = useShell();
  const navigate = useNavigate();
  const currency = useQuery(settingsQuery).data?.baseCurrency;
  const total = netWorthOf(accounts).total;
  const move = worth.data ? netWorthMove(total, worth.data.deltas) : null;
  const values = worth.data ? netWorthSeries(total, worth.data.deltas, from, today).map((p) => p.value) : [];
  const lines = new Map(creditLines(accounts).map((l) => [l.id, l]));
  const symbol = currencySymbol(currency);
  const moveText = move ? `${move.change >= 0 ? "+" : "−"}${formatWhole(Math.abs(move.change))} in the last 30 days` : null;
  const trendLabel = hidden || !move ? "Net worth over the last 30 days" : `Net worth over the last 30 days, ${move.direction === "flat" ? "no change" : move.direction === "up" ? "up" : "down"} ${formatWhole(Math.abs(move.change))}`;

  return (
    <Panel as="article" aria-labelledby="home-net-worth" className="relative flex flex-col overflow-hidden bg-[radial-gradient(70%_90%_at_100%_0%,var(--t-hero-home-end)_0%,var(--t-hero-surface)_55%,var(--t-card)_100%)] @3xl:col-span-2 @6xl:col-span-1">
      <div className="flex items-start justify-between gap-3">
        <h2 id="home-net-worth" className="flex items-center gap-2 font-sans text-footnote font-semibold text-ink2">
          Net worth
          <button type="button" onClick={toggle} aria-pressed={hidden} aria-label="Hide balance" title={hidden ? "Show balance" : "Hide balance"} className="grid size-7 place-items-center rounded-full text-ink3 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:size-11">
            {hidden ? <EyeOff className="size-4" aria-hidden="true" /> : <Eye className="size-4" aria-hidden="true" />}
          </button>
        </h2>
        {currency ? (
          <span className="inline-flex items-center gap-1.5 rounded-full bg-well px-3 py-1.5 text-caption2 font-bold text-ink ring-1 ring-line2">
            <span aria-hidden="true" className="grid size-[1.125rem] place-items-center rounded-full bg-card2 text-caption2">
              {symbol}
            </span>
            {currency}
          </span>
        ) : null}
      </div>
      <div className="mt-2 flex items-end justify-between gap-3">
        <p className="tabular font-display text-figure font-extrabold text-ink">{mask(formatWhole(total))}</p>
        <NetWorthSparkline values={values} label={trendLabel} />
      </div>
      <p className="mt-3 flex min-h-[1.5rem] flex-wrap items-center gap-2 text-caption2">
        {move && move.direction !== "flat" ? (
          <>
            {move.percent !== null ? (
              <DeltaChip tone={move.direction === "up" ? "good" : "bad"} direction={move.direction}>
                {mask(percentText(move.percent))}
              </DeltaChip>
            ) : null}
            <span className="font-semibold text-ink2">{mask(moveText ?? "")}</span>
          </>
        ) : move ? (
          <span className="font-semibold text-ink2">No change in the last 30 days</span>
        ) : worth.isError ? (
          <span className="font-semibold text-ink2">Couldn't check how it moved</span>
        ) : (
          <span aria-hidden="true" className="text-transparent">·</span>
        )}
      </p>
      <div className="mt-4 flex flex-wrap gap-2">
        <Button variant="ghost" className={EMBER_BUTTON} onClick={() => openNewEntry()}>
          <Plus strokeWidth={2.6} aria-hidden="true" />
          New entry
        </Button>
        <Button variant="ghost" className={WELL_BUTTON} onClick={() => openNewEntry({ type: "transfer" })}>
          <ArrowLeftRight aria-hidden="true" />
          Move money
        </Button>
        <Button variant="ghost" className={WELL_BUTTON} asChild>
          <Link to="/review">
            <Receipt aria-hidden="true" />
            Review
          </Link>
        </Button>
        <ActionMenu
          label="More actions"
          variant="secondary"
          className={`${WELL_BUTTON} px-3`}
          items={[
            { icon: ChevronRight, label: "Open Plan", onSelect: () => void navigate({ to: "/plan" }) },
            { icon: ChevronRight, label: "Open Trends", onSelect: () => void navigate({ to: "/plan/trends" }) },
            { icon: ChevronRight, label: "Open Accounts", onSelect: () => void navigate({ to: "/accounts" }) },
          ]}
        />
      </div>
      <div className="mt-5 mb-2.5 flex items-center justify-between text-footnote font-bold">
        <span>
          Accounts <span className="font-semibold text-ink2">{accounts.length}</span>
        </span>
        <Link to="/accounts" className="inline-flex items-center gap-0.5 rounded-sm text-caption2 font-semibold text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          View all
          <ChevronRight className="size-3.5" aria-hidden="true" />
        </Link>
      </div>
      <ul className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,9rem),1fr))] gap-2.5">
        {accounts.slice(0, 3).map((a) => (
          <li key={a.id} className="min-w-0">
            <NetWorthAccountTile account={a} line={a.card ? lines.get(a.card.creditLineId) : undefined} />
          </li>
        ))}
      </ul>
    </Panel>
  );
}
