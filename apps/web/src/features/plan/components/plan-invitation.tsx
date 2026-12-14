import { CalendarRange, PiggyBank, Wallet } from "lucide-react";
import { HeroSurface } from "@/components/brand/hero-surface";
import { Button } from "@/components/ui/button";
import { PLAN_HERO_CLASS } from "../utils/plan-hero";

const GIVES = [
  { icon: Wallet, text: "What's left to spend this month" },
  { icon: CalendarRange, text: "An amount for each day" },
  { icon: PiggyBank, text: "Needs, wants and savings against your pay" },
];

/**
 * The hero with no figure yet (no take-home pay, no 3-month average, no budgets): an invitation, one action. It
 * says what the person gets, not what the system needs.
 */
export function PlanInvitation({ onSetUp }: { onSetUp: () => void }) {
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="plan-invite" className={`${PLAN_HERO_CLASS} lg:flex-row lg:items-center lg:justify-between`}>
      <div className="flex min-w-0 flex-col items-start gap-2">
        <h2 id="plan-invite" className="font-display text-title2 text-balance">
          Know what's left to spend each month
        </h2>
        <p className="max-w-[48ch] text-body-sm text-hero-ink2">Add your take-home pay, and Trace takes away savings, bills and what you've spent, then tells you what's left for the rest of the month.</p>
        <Button className="mt-3" onClick={onSetUp}>
          See what's left to spend
        </Button>
      </div>
      <ul className="flex min-w-0 flex-col gap-3 lg:basis-2/5">
        {GIVES.map(({ icon: Icon, text }) => (
          <li key={text} className="flex items-center gap-3 text-body-sm">
            <span className="grid size-9 shrink-0 place-items-center rounded-full bg-hero-line" aria-hidden="true">
              <Icon className="size-4.5" />
            </span>
            {text}
          </li>
        ))}
      </ul>
    </HeroSurface>
  );
}
