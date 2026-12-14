import { Link } from "@tanstack/react-router";
import { type Account, accountSubtitle } from "@trace/shared/accounts";
import { cardFigure, cardNote, signedMoney } from "@trace/shared/money-display";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountFace } from "../utils/account-face";

/** The drawn card's box, shared with its skeleton so both hold the same height: a 1.6 card face. */
export const MINI_CARD_FRAME = "flex aspect-[1.6] min-w-0 flex-col justify-between rounded-md p-3.5";

/** A small drawn card for one account: its name and balance (a card shows what is owed, with "owed"); it opens that account's transactions. */
export function MiniAccountCard({ account: a }: { account: Account }) {
  const { mask } = useHideBalance();
  const [from, to] = accountFace(a);
  // A card shows what is owed as a plain figure with "owed" (never a minus, never "−₹0"); others are signed.
  const figure = a.type === "credit_card" ? cardFigure(a.balance, { whole: true }) : null;
  const amount = mask(figure ? figure.amount : signedMoney(a.balance, { whole: true }));
  const note = figure ? cardNote(figure.state) : null;
  return (
    <Link
      to="/transactions"
      search={{ accountId: a.id }}
      aria-label={`${a.name}, ${accountSubtitle(a)}: ${amount}${note ? ` ${note}` : ""}`}
      className={`tabular ${MINI_CARD_FRAME} text-white outline-none ring-1 ring-white/10 focus-visible:ring-3 focus-visible:ring-ring/40`}
      style={{ background: `linear-gradient(135deg, ${from}, ${to})` }}
    >
      <span className="truncate text-caption text-white/85">{a.name}</span>
      <span className="flex min-w-0 items-baseline gap-1.5">
        <span className="truncate font-display text-title3">{amount}</span>
        {note ? <span className="shrink-0 text-caption text-white/85">{note}</span> : null}
      </span>
    </Link>
  );
}
