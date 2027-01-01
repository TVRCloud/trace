import { Link } from "@tanstack/react-router";
import { ArrowDownUp, CalendarClock, PieChart, Wallet } from "lucide-react";

const PLACES = [
  { to: "/transactions", icon: ArrowDownUp, name: "Transactions", body: "Every payment in and out" },
  { to: "/plan", icon: PieChart, name: "Plan", body: "What is left, and your budgets" },
  { to: "/recurring", icon: CalendarClock, name: "Bills", body: "Rent, recharge, subscriptions" },
  { to: "/accounts", icon: Wallet, name: "Accounts", body: "Banks, cash and cards" },
] as const;

/** "What is where": four doors, shown while Home has nothing to report yet. */
export function WhatIsWhere() {
  return (
    <section aria-labelledby="home-what-is-where" className="@container">
      <h2 id="home-what-is-where" className="mb-3 font-display text-title3 font-extrabold text-ink">
        What is where
      </h2>
      <ul className="grid grid-cols-1 gap-4 @xs:grid-cols-2 @3xl:grid-cols-4">
        {PLACES.map(({ to, icon: Icon, name, body }) => (
          <li key={to} className="flex">
            <Link to={to} className="panel flex w-full min-w-0 flex-col gap-1.5 p-4 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
              <Icon className="size-5 text-link" aria-hidden="true" />
              <span className="mt-2 text-subhead font-semibold text-ink">{name}</span>
              <span className="text-footnote text-ink2">{body}</span>
            </Link>
          </li>
        ))}
      </ul>
    </section>
  );
}
