import { Link } from "@tanstack/react-router";
import { type Account, accountSubtitle } from "@trace/shared/accounts";
import { cardFaces } from "@trace/ui-tokens";
import { Skeleton } from "@/components/ui/skeleton";
import { cardFigure, cardNote, signedMoney } from "@trace/shared/money-display";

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
          // A card shows what is owed as a plain figure with "owed" (never a minus, never "−₹0"); others are signed.
          const figure = a.type === "credit_card" ? cardFigure(a.balance, { whole: true }) : null;
          const amount = figure ? figure.amount : signedMoney(a.balance, { whole: true });
          const note = figure ? cardNote(figure.state) : null;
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
                  <span className="flex items-baseline gap-1.5">
                    <span className="tabular truncate font-display text-title3">{amount}</span>
                    {note ? <span className="shrink-0 text-caption text-white/80">{note}</span> : null}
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

/** The strip while accounts load: one card in the card's own width and shape, so the page below doesn't jump. */
export function AccountsStripSkeleton() {
  return (
    <section aria-busy="true" aria-labelledby="home-accounts">
      <h2 id="home-accounts" className="mb-2 text-headline">
        Accounts
      </h2>
      <span className="sr-only" role="status">
        Loading your accounts
      </span>
      <div aria-hidden="true" className="pb-2">
        <Skeleton className="aspect-[1.586] w-[min(70%,13rem)] rounded-lg" />
      </div>
    </section>
  );
}
