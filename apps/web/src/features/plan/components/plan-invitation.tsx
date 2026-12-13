import { HeroSurface } from "@/components/brand/hero-surface";
import { Button } from "@/components/ui/button";

/**
 * The hero with no figure yet (no take-home pay, no 3-month average, no budgets): an invitation, one action. It
 * says what the person gets, not what the system needs.
 */
export function PlanInvitation({ onSetUp }: { onSetUp: () => void }) {
  return (
    <HeroSurface as="section" tone="plan" aria-labelledby="plan-invite" className="flex flex-col items-start gap-2 p-6">
      <h2 id="plan-invite" className="font-display text-title2 text-balance">
        Know what's left to spend each month
      </h2>
      <p className="max-w-[44ch] text-body-sm text-hero-ink2">Add your take-home pay, and Trace takes away savings, bills and what you've spent, then tells you what's left for the rest of the month.</p>
      <Button className="mt-3" onClick={onSetUp}>
        See what's left to spend
      </Button>
    </HeroSurface>
  );
}
