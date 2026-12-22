import { Link } from "@tanstack/react-router";
import { type Account, type CreditLine, atLineBalance } from "@trace/shared/accounts";
import { cardFigure, signedMoney } from "@trace/shared/money-display";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { SWATCH_CLASS, cardLook, kindTag } from "../utils/account-look";

const CARD_STATE = { owed: "Owed", in_credit: "In credit", settled: "Settled" } as const;

/** One of the three account tiles in the net worth panel: a small card swatch, the name, what kind it is and the balance (a card shows what is owed). It opens that account's payments. */
export function NetWorthAccountTile({ account: own, line }: { account: Account; line?: CreditLine }) {
  const { mask } = useHideBalance();
  const a = atLineBalance(own, line);
  const owes = a.type === "credit_card";
  const figure = owes ? cardFigure(a.balance, { whole: true }) : null;
  const amount = mask(figure ? figure.amount : signedMoney(a.balance, { whole: true }));
  const state = figure ? CARD_STATE[figure.state] : null;
  const tag = state ?? kindTag(a.type);
  return (
    <Link
      to="/transactions"
      search={{ accountId: own.id }}
      aria-label={`${a.name}, ${tag}: ${amount}`}
      className="min-w-0 rounded-well bg-gradient-to-br from-card2 to-well p-3 ring-1 ring-line2 outline-none hover:ring-line focus-visible:ring-3 focus-visible:ring-ring/40"
    >
      <span className="flex items-center justify-between gap-2 text-caption2">
        <span className="flex min-w-0 items-center gap-1.5 font-bold text-ink">
          <span aria-hidden="true" className={cn("h-[1.125rem] w-[1.625rem] shrink-0 rounded-[0.3125rem]", SWATCH_CLASS[cardLook(a.type)])} />
          <span className="truncate">{a.name}</span>
        </span>
        <span className={cn("shrink-0 font-bold", figure?.state === "owed" ? "text-link" : "text-income")}>• {tag}</span>
      </span>
      <span className="tabular mt-2.5 block truncate font-display text-headline font-extrabold text-ink">{amount}</span>
    </Link>
  );
}
