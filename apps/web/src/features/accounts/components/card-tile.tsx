import { Link } from "@tanstack/react-router";
import { type Account, type CreditLine, atLineBalance, ordinalDay } from "@trace/shared/accounts";
import { CreditCard } from "lucide-react";
import type { ReactNode } from "react";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { statusOf } from "../utils/card-status";
import { CardDetail } from "./card-detail";
import { CardFace } from "./card-face";

/**
 * One card as a row: its drawn face (colour, last digits, what is owed) at the leading edge, its bill day, due day and
 * where it stands beside it, filling the width from `lg`; stacked on a phone. `children` goes under the details (the
 * limit's use, when the card has a limit to itself). Opens the account; a card that owes has "Pay bill" under it.
 */
export function CardTile({ account: own, today, line, canPay, children }: { account: Account; today: string; line?: CreditLine; canPay?: boolean; children?: ReactNode }) {
  const { openNewEntry } = useShell();
  // Cards on one limit show what the line owes (ADR 0028, owed follows the line).
  const account = atLineBalance(own, line);
  const { mask } = useHideBalance();
  const { billDay, dueDay } = account.card ?? { billDay: null, dueDay: null };
  const status = statusOf(account, today, mask);
  return (
    <li className="flex min-w-0 flex-col gap-3">
      <Link
        to="/accounts/$accountId"
        params={{ accountId: own.id }}
        className="flex flex-col gap-4 rounded-lg outline-none focus-visible:ring-3 focus-visible:ring-ring/40 lg:flex-row lg:items-center lg:gap-6"
      >
        <div className="w-full max-w-sm shrink-0 lg:w-[clamp(16rem,32%,22rem)]">
          <CardFace account={account} />
        </div>
        <div className="flex min-w-0 flex-1 flex-col gap-3">
          <dl className="flex flex-col gap-1.5 px-1 lg:px-0">
            <CardDetail label="Bill date" value={billDay ? `The ${ordinalDay(billDay)}` : "Not set"} tone={billDay ? undefined : "text-link"} />
            <CardDetail label="Due date" value={dueDay ? `The ${ordinalDay(dueDay)}` : "Not set"} tone={dueDay ? undefined : "text-link"} />
            <CardDetail label="Statement" value={status.text} tone={status.tone} />
          </dl>
          {children}
        </div>
      </Link>
      {canPay && account.balance < 0 ? (
        // Outside the link: paying is its own action. The transfer goes into this card, as on its account page.
        <Button variant="secondary" className="self-start" aria-label={`Pay bill for ${own.name}`} onClick={() => openNewEntry({ type: "transfer", toAccountId: own.id })}>
          <CreditCard /> Pay bill
        </Button>
      ) : null}
    </li>
  );
}
