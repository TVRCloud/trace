import { Link } from "@tanstack/react-router";
import { type Account, accountOwes, accountSubtitle } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { cardFaces } from "@trace/ui-tokens";

/** Accounts as small wallet cards in a row that scrolls sideways (old Home strip); each opens its transactions. */
export function AccountsStrip({ accounts }: { accounts: Account[] }) {
  return (
    <section aria-labelledby="home-accounts">
      <div className="mb-2 flex items-baseline justify-between">
        <h2 id="home-accounts" className="text-headline">
          Accounts
        </h2>
        <Link to="/accounts" className="text-subhead text-link hover:underline">
          See all
        </Link>
      </div>
      <ul className="flex snap-x gap-3 overflow-x-auto pb-2">
        {accounts.map((a) => {
          const [from, to] = a.color ? [`var(--t-row-${a.color})`, `color-mix(in oklch, var(--t-row-${a.color}), black 50%)`] : cardFaces.type[a.type];
          const owes = accountOwes(a);
          return (
            <li key={a.id} className="w-[min(70%,13rem)] shrink-0 snap-start">
              <Link
                to="/transactions"
                search={{ accountId: a.id }}
                className="flex aspect-[1.586] flex-col justify-between rounded-lg p-4 text-white outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
                style={{ background: `linear-gradient(135deg, ${from}, ${to})` }}
              >
                <span className="truncate text-caption text-white/80">{accountSubtitle(a)}</span>
                <span>
                  <span className="block truncate text-footnote text-white/85">{a.name}</span>
                  <span className="tabular block truncate font-display text-title3">
                    {owes ? "−" : ""}
                    {formatMoney(Math.abs(a.balance), { whole: true })}
                  </span>
                </span>
              </Link>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
