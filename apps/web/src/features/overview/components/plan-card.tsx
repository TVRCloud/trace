import { Link } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import type { MoneyPlan } from "@trace/shared/money-plan";
import { savingsText, wantsPaceText } from "@trace/shared/plan-text";
import { CardHeader } from "@/components/layout/card-header";
import { Button } from "@/components/ui/button";
import { Meter } from "@/components/ui/meter";
import { TextLink } from "@/components/ui/text-link";
import { HeroSurface } from "@/components/brand/hero-surface";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { monthName } from "../utils/home-header";

const money = (p: number) => formatMoney(p, { whole: true });

function Bar({ label, value, target, color, over }: { label: string; value: number; target: number; color: string; over?: boolean }) {
  const { mask } = useHideBalance();
  const words = `${money(value)} / ${money(target)}`;
  return (
    <div className="tabular flex flex-col gap-1.5">
      <div className="flex justify-between gap-3 text-body-sm">
        <span>{label}</span>
        <span className={cn(over ? "text-hero-home-link" : "text-hero-ink2")} aria-hidden="true">
          {mask(words)}
        </span>
      </div>
      <Meter label={label} value={value} max={target} color={color} onHero valueText={mask(`${money(value)} of ${money(target)}`)} />
    </div>
  );
}

/**
 * Home's "December plan" card on the sea-green wash: needs, wants and saved against the plan's split, and the plan's own
 * sentence (wants against pace, and what is still to save). With no split it invites you to set one up on Plan.
 */
export function PlanCard({ plan, month }: { plan: MoneyPlan; month: string }) {
  const { mask } = useHideBalance();
  const split = plan.split;
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="home-plan" className="flex h-full flex-col gap-3 rounded-lg p-5">
      <CardHeader id="home-plan" title={`${monthName(month)} plan`} action={<TextLink to="/plan" tone="plan">Open plan</TextLink>} />
      {split ? (
        <>
          <Bar label="Needs" value={split.needs.spent} target={split.needs.target} color="var(--t-hero-plan-link)" />
          <Bar label="Wants" value={split.wants.spent} target={split.wants.target} color="var(--t-hero-home-today)" over={split.wants.spent > split.wants.target} />
          <Bar label="Saved" value={split.savings.saved} target={split.savings.target} color="var(--t-income)" />
          <p className="tabular mt-auto text-footnote text-hero-ink2">{mask(`${wantsPaceText(split.wants)} ${savingsText(split.savings)}`)}</p>
        </>
      ) : (
        <div className="flex flex-1 flex-col items-start justify-center gap-3">
          <p className="max-w-[40ch] text-body-sm text-hero-ink2">
            Tell Trace your take-home pay and how you want to split it. You get an amount you can spend each day, and needs, wants and savings tracked against it.
          </p>
          <Button asChild>
            <Link to="/plan">Plan your month</Link>
          </Button>
        </div>
      )}
    </HeroSurface>
  );
}

/** The plan card while it loads: its title and three bars. */
export function PlanCardSkeleton() {
  return (
    <HeroSurface tone="plan" aria-busy="true" className="flex h-full flex-col gap-3 rounded-lg p-5">
      <CardHeader title="Plan" />
      <span className="sr-only" role="status">
        Loading your plan
      </span>
      <div aria-hidden="true" className="flex flex-col gap-4">
        {[0, 1, 2].map((i) => (
          <div key={i} className="flex flex-col gap-2">
            <div className="h-3.5 w-[40%] animate-[pulse_1.5s_ease-in-out_infinite] rounded-md bg-hero-line motion-reduce:animate-none" />
            <div className="h-2 w-full animate-[pulse_1.5s_ease-in-out_infinite] rounded-full bg-hero-line motion-reduce:animate-none" />
          </div>
        ))}
      </div>
    </HeroSurface>
  );
}
