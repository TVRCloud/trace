import { type Account } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Skeleton } from "@/components/ui/skeleton";
import { TextLink } from "@/components/ui/text-link";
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
    <Card aria-labelledby="home-accounts">
      <CardHeader id="home-accounts" title="Your cards and accounts" action={<TextLink to="/accounts">See all</TextLink>} />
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
    </Card>
  );
}

/**
 * The card while accounts load, in its real shape: the title, three card faces and the totals line (about 14rem tall,
 * like the loaded card), so the row below doesn't jump when the answer arrives.
 */
export function AccountsCardSkeleton() {
  return (
    <Card aria-busy="true" aria-labelledby="home-accounts">
      <CardHeader id="home-accounts" title="Your cards and accounts" />
      <span className="sr-only" role="status">
        Loading your accounts
      </span>
      <ul aria-hidden="true" className="grid flex-1 grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] content-center gap-3">
        {[0, 1, 2].map((i) => (
          <li key={i} className="min-w-0">
            <div className="flex aspect-[1.6] min-w-0 flex-col justify-between rounded-md bg-muted p-3.5 animate-[pulse_1.5s_ease-in-out_infinite] motion-reduce:animate-none">
              <Skeleton className="h-3 w-[45%] bg-card2" />
              <Skeleton className="h-5 w-[65%] bg-card2" />
            </div>
          </li>
        ))}
      </ul>
      <div aria-hidden="true" className="flex flex-wrap justify-between gap-x-5 gap-y-1.5 border-t border-line2 pt-3">
        <Skeleton className="h-4 w-[30%]" />
        <Skeleton className="h-4 w-[26%]" />
        <Skeleton className="h-4 w-[28%]" />
      </div>
    </Card>
  );
}
