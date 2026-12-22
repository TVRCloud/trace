import { Link } from "@tanstack/react-router";
import { Check } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";

/** "N payments to check" with Review now (Home redesign): shown only while something waits in Review; not on the rail. */
export function SidebarReviewCard() {
  const { reviewCount } = useShell();
  if (reviewCount <= 0) return null;
  return (
    <section aria-label="Payments to check" className="rounded-xl bg-[radial-gradient(130%_120%_at_100%_0%,var(--color-review-glow)_0%,var(--color-hero-surface)_55%,var(--color-card)_100%)] p-4 ring-1 ring-line2 group-data-[collapsible=icon]:hidden">
      <span aria-hidden="true" className="grid size-8 place-items-center rounded-xl bg-gradient-to-br from-ember-start to-hero text-on-hero">
        <Check className="size-4" strokeWidth={2.4} />
      </span>
      <p className="mt-2.5 text-body-sm font-extrabold text-ink">{reviewCount === 1 ? "1 payment to check" : `${reviewCount} payments to check`}</p>
      <p className="mt-0.5 mb-3 text-footnote text-ink2">Read from your bank messages. Confirm or fix them.</p>
      <Link to="/review" className="block rounded-control bg-primary py-2 text-center text-body-sm font-extrabold text-primary-foreground outline-none hover:bg-primary/90 focus-visible:ring-3 focus-visible:ring-ring/40">
        Review now
      </Link>
    </section>
  );
}
