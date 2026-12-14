import { Link } from "@tanstack/react-router";
import { CalendarClock, CalendarDays, TrendingUp } from "lucide-react";

const LINK = "flex items-center gap-2 rounded-full bg-card px-3.5 py-2 text-subhead ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

/** Plan's other rooms as a row of pills: Trends, Bills and the Weekly recap. */
export function PlanLinks() {
  return (
    <nav aria-label="More from Plan" className="flex flex-wrap gap-2">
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
