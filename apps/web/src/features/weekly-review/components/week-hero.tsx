import type { Category } from "@trace/shared/categories";
import { formatWhole } from "@trace/shared/money";
import { signedAmount } from "@trace/shared/money-display";
import { type WeeklyReview, weekChange } from "@trace/shared/weekly-review";
import { TrendingDown, TrendingUp } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { changeText } from "../utils/review-text";
import { TopCategories } from "./top-categories";

/**
 * The week at a glance (direction B): what was spent as the big figure, against the week before in words (down is good,
 * up is not, never the only signal), what was received, and the top categories as bars beside it. Padding is the Home hero's.
 */
export function WeekHero({ data, categories }: { data: WeeklyReview; categories: Map<string, Category> }) {
  const { mask } = useHideBalance();
  const { direction } = weekChange(data.spent, data.previousSpent);
  const Arrow = direction === "less" ? TrendingDown : direction === "more" ? TrendingUp : null;
  return (
    <HeroSurface as="section" aria-label="This week in total" className="grid grid-cols-1 gap-x-[clamp(1.5rem,4vw,3.5rem)] gap-y-6 rounded-lg p-[clamp(1.25rem,2.5vw,1.875rem)] lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)]">
      <div className="flex min-w-0 flex-col gap-1.5">
        <p className="text-subhead text-hero-ink2">{data.running ? "Spent so far" : "Spent"}</p>
        <p className="tabular font-display text-figure-lg">{mask(formatWhole(data.spent))}</p>
        <p className="tabular flex items-center gap-1.5 text-body-sm text-hero-ink2">
          {Arrow ? <Arrow className={direction === "less" ? "size-4 shrink-0 text-income" : "size-4 shrink-0 text-expense"} aria-hidden="true" /> : null}
          {mask(changeText(data.spent, data.previousSpent, data.running))}
        </p>
        <p className="mt-auto pt-4 text-body-sm">
          {data.income > 0 ? (
            <>
              <span className="text-hero-ink2">Received </span>
              <span className="tabular font-semibold">{mask(signedAmount("income", data.income, { whole: true }))}</span>
            </>
          ) : (
            <span className="text-hero-ink2">Nothing received</span>
          )}
        </p>
      </div>
      {data.topCategories.length ? <TopCategories items={data.topCategories} total={data.spent} categories={categories} /> : null}
    </HeroSurface>
  );
}
