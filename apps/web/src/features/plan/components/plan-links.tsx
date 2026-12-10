import { Link } from "@tanstack/react-router";
import { CalendarClock, ChevronRight, HandCoins, PiggyBank } from "lucide-react";

/** The other plans: bills and recurring, and the ones to come. */
export function PlanLinks() {
  return (
    <section className="flex flex-col gap-2">
      <Link to="/recurring" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
        <CalendarClock className="size-5 text-ink2" aria-hidden="true" />
        <span className="flex-1 text-body">Bills and recurring</span>
        <ChevronRight className="size-5 text-ink2" aria-hidden="true" />
      </Link>
      {[
        { icon: PiggyBank, title: "Goals", detail: "Coming soon" },
        { icon: HandCoins, title: "Lent and borrowed", detail: "Coming soon" },
      ].map((x) => (
        <div key={x.title} className="flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2">
          <x.icon className="size-5 text-ink2" aria-hidden="true" />
          <span className="flex-1 text-body">{x.title}</span>
          <span className="rounded-full bg-card2 px-2.5 py-1 text-caption text-ink2">{x.detail}</span>
        </div>
      ))}
    </section>
  );
}
