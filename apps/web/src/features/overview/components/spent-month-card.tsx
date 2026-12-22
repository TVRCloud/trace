import { Link, useNavigate } from "@tanstack/react-router";
import { daysInMonth } from "@trace/shared/dates";
import { formatWhole } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";
import { ArrowLeftRight, ArrowRight, ChevronRight, Eye, EyeOff, Plus, Receipt } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";
import { DeltaChip } from "@/components/layout/delta-chip";
import { Panel } from "@/components/layout/panel";
import { ActionMenu } from "@/components/ui/action-menu";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON, WELL_BUTTON } from "@/components/ui/ember-button";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { spentHero } from "../utils/spent-hero";
import { SpendChart } from "./spend-chart";

/**
 * Home's first panel (Home redesign): what was spent this month (the eye hides every figure), "of" the month's plan
 * with a chip for how far under or over the plan's pace it is today, the month drawn as an ember line against the plan's
 * dashed one, and the main actions. All of it comes from the overview, so it needs no request of its own. Without a plan the
 * figure stands alone beside a "Plan your month" invite and the chart has no plan line.
 */
export function SpentMonthCard({ overview }: { overview: Overview }) {
  const { hidden, toggle, mask } = useHideBalance();
  const { openNewEntry } = useShell();
  const navigate = useNavigate();
  const hero = spentHero(overview);
  const days = overview.month.days.map((d) => d.spent);
  const chartLabel = hidden ? "Spending this month against your plan" : hero.summary;

  return (
    <Panel as="article" aria-labelledby="home-spent-month" className="relative flex flex-col overflow-hidden bg-[radial-gradient(70%_90%_at_100%_0%,var(--t-hero-home-end)_0%,var(--t-hero-surface)_55%,var(--t-card)_100%)] @3xl:col-span-2 @min-[60rem]:col-span-1">
      <div className="flex items-center gap-2">
        <h2 id="home-spent-month" className="font-sans text-footnote font-semibold text-ink2">
          Spent this month
        </h2>
        <button type="button" onClick={toggle} aria-pressed={hidden} aria-label="Hide balance" title={hidden ? "Show balance" : "Hide balance"} className="grid size-7 place-items-center rounded-full text-ink3 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:size-11">
          {hidden ? <EyeOff className="size-4" aria-hidden="true" /> : <Eye className="size-4" aria-hidden="true" />}
        </button>
      </div>
      <div className="mt-2 flex flex-wrap items-baseline gap-x-3 gap-y-1">
        <p className="tabular font-display text-figure font-extrabold text-ink">{mask(formatWhole(hero.spent))}</p>
        {hero.of ? <p className="tabular text-subhead font-semibold text-ink2">{mask(hero.of)}</p> : null}
      </div>
      <p className="mt-3 flex min-h-[1.5rem] flex-wrap items-center gap-2 text-caption2">
        {hero.chip ? (
          <DeltaChip tone={hero.chip.tone} direction={hero.chip.direction}>
            {mask(hero.chip.text)}
          </DeltaChip>
        ) : !hero.hasPlan ? (
          <TextLink to="/plan" tone="home" size="footnote">
            <span>
              Plan your month<span className="font-normal text-ink2"> and see what you can spend each day</span>
            </span>
            <ArrowRight aria-hidden="true" />
          </TextLink>
        ) : null}
      </p>
      <SpendChart spent={days} days={daysInMonth(overview.today)} planTotal={hero.planTotal} tooltip={mask(hero.tooltip)} label={chartLabel} />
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
    </Panel>
  );
}
