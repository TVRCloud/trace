import { Link } from "@tanstack/react-router";
import { CalendarClock, CalendarDays, ChevronRight, TrendingUp } from "lucide-react";

/** Plan's other rooms: Trends, Bills and the Weekly recap. */
export function PlanLinks() {
  return (
    <section className="flex flex-col gap-2">
      <Link to="/plan/trends" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
        <TrendingUp className="size-5 text-ink2" aria-hidden="true" />
        <span className="flex-1 text-body">Trends</span>
        <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
      </Link>
      <Link to="/recurring" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
        <CalendarClock className="size-5 text-ink2" aria-hidden="true" />
        <span className="flex-1 text-body">Bills</span>
        <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
      </Link>
      <Link to="/weekly-review" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
        <CalendarDays className="size-5 text-ink2" aria-hidden="true" />
        <span className="flex-1 text-body">Weekly recap</span>
        <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
      </Link>
    </section>
  );
}
