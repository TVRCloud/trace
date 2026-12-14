import { Link } from "@tanstack/react-router";
import { formatWhole } from "@trace/shared/money";
import type { MoneyPlan } from "@trace/shared/money-plan";
import { savingsText, wantsPaceText } from "@trace/shared/plan-text";
import { CardHeader } from "@/components/layout/card-header";
import { Button } from "@/components/ui/button";
import { Meter } from "@/components/ui/meter";
import { Skeleton } from "@/components/ui/skeleton";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { TextLink } from "@/components/ui/text-link";
import { HeroSurface } from "@/components/brand/hero-surface";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { monthName } from "../utils/home-header";

/** The bone colour on the plan wash. */
const BONE = "bg-hero-line";

function Bar({ label, value, target, color, over }: { label: string; value: number; target: number; color: string; over?: boolean }) {
  const { mask } = useHideBalance();
  const words = `${formatWhole(value)} / ${formatWhole(target)}`;
  return (
    <div className="tabular flex flex-col gap-1.5">
      <div className="flex justify-between gap-3 text-body-sm">
        <span>{label}</span>
        <span className={cn(over ? "text-hero-home-link" : "text-hero-ink2")} aria-hidden="true">
          {mask(words)}
        </span>
      </div>
      <Meter label={label} value={value} max={target} color={color} onHero valueText={mask(`${formatWhole(value)} of ${formatWhole(target)}`)} />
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

/**
 * The plan card while it loads, in the loaded card's shape (the split case): the same surface, header, three bars (a
 * label line and a track each) and the closing sentence, cut from text of the real size, so the row holds its height.
 */
export function PlanCardSkeleton() {
  return (
    <HeroSurface tone="plan" aria-busy="true" className="flex h-full flex-col gap-3 rounded-lg p-5">
      <CardHeader
        title="Plan"
        action={
          <span className="text-subhead font-medium">
            <SkeletonText className={BONE}>Open plan</SkeletonText>
          </span>
        }
      />
      <span className="sr-only" role="status">
        Loading your plan
      </span>
      {["Needs", "Wants", "Saved"].map((label) => (
        <div key={label} aria-hidden="true" className="tabular flex flex-col gap-1.5">
          <div className="flex justify-between gap-3 text-body-sm">
            <SkeletonText className={BONE}>{label}</SkeletonText>
            <SkeletonText className={BONE}>₹00,000 / ₹00,000</SkeletonText>
          </div>
          <Skeleton tone="hero" className="h-2 rounded-full" />
        </div>
      ))}
      <p aria-hidden="true" className="tabular mt-auto text-footnote">
        <SkeletonText className={BONE}>Wants are on pace. ₹00,000 still to save.</SkeletonText>
      </p>
    </HeroSurface>
  );
}
