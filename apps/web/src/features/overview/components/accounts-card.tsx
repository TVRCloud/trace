import { Link } from "@tanstack/react-router";
import { type Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountsSummary } from "../utils/accounts-summary";
import { MiniAccountCard } from "./mini-account-card";

const money = (p: number) => formatMoney(p, { whole: true });

/** Home's "Your cards and accounts": the first three accounts as small drawn cards, and a line of what you have, owe on cards and can still use. */
export function AccountsCard({ accounts }: { accounts: Account[] }) {
  const { mask } = useHideBalance();
  const summary = accountsSummary(accounts);
  const figures = [
    { label: "Money you have", value: summary.own },
    { label: "Owed on cards", value: summary.owed },
    ...(summary.available !== null ? [{ label: "Credit available", value: summary.available }] : []),
  ];
  return (
    <section aria-labelledby="home-accounts" className="flex flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2">
      <div className="flex items-center justify-between gap-3">
        <h2 id="home-accounts" className="text-headline">
          Your cards and accounts
        </h2>
        <Link to="/accounts" className="rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          All accounts
        </Link>
      </div>
      <ul className="grid flex-1 grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] content-center gap-3">
        {accounts.slice(0, 3).map((a) => (
          <li key={a.id} className="min-w-0">
            <MiniAccountCard account={a} />
          </li>
        ))}
      </ul>
      <dl className="tabular flex flex-wrap justify-between gap-x-5 gap-y-1.5 border-t border-line2 pt-3 text-footnote text-ink2">
        {figures.map((f) => (
          <div key={f.label} className="flex gap-1.5">
            <dt>{f.label}</dt>
            <dd className="font-semibold text-ink">{mask(money(f.value))}</dd>
          </div>
        ))}
      </dl>
    </section>
  );
}

/** The card while accounts load: its title and three card shapes, so the page below doesn't jump. */
export function AccountsCardSkeleton() {
  return (
    <section aria-busy="true" aria-labelledby="home-accounts" className="flex flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2">
      <h2 id="home-accounts" className="text-headline">
        Your cards and accounts
      </h2>
      <span className="sr-only" role="status">
        Loading your accounts
      </span>
      <div aria-hidden="true" className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] gap-3">
        {[0, 1, 2].map((i) => (
          <div key={i} className="aspect-[1.6] animate-[pulse_1.5s_ease-in-out_infinite] rounded-md bg-muted motion-reduce:animate-none" />
        ))}
      </div>
    </section>
  );
}
