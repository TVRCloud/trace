import { Link } from "@tanstack/react-router";
import { CalendarClock, CalendarDays, TrendingUp } from "lucide-react";

const LINK = "flex min-h-11 shrink-0 items-center gap-2 rounded-full bg-card px-3.5 text-subhead whitespace-nowrap ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

/** Plan's other rooms as a row of pills: Trends, Bills and the Weekly recap. One row always: on a narrow phone it scrolls sideways (no scrollbar on touch; the focus ring has room). */
export function PlanLinks() {
  return (
    <nav aria-label="More from Plan" className="-mx-1 -my-1 flex gap-2 overflow-x-auto overscroll-x-contain px-1 py-1 pointer-coarse:[scrollbar-width:none] pointer-coarse:[&::-webkit-scrollbar]:hidden">
      <Link to="/plan/trends" className={LINK}>
        <TrendingUp className="size-4.5 text-ink2" aria-hidden="true" />
        Trends
      </Link>
      <Link to="/recurring" className={LINK}>
        <CalendarClock className="size-4.5 text-ink2" aria-hidden="true" />
        Bills
      </Link>
      <Link to="/weekly-review" className={LINK}>
        <CalendarDays className="size-4.5 text-ink2" aria-hidden="true" />
        Weekly recap
      </Link>
    </nav>
  );
}
