import { Link } from "@tanstack/react-router";
import { type Account, ordinalDay } from "@trace/shared/accounts";
import type { ReactNode } from "react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { statusOf } from "../utils/card-status";
import { CardDetail } from "./card-detail";
import { CardFace } from "./card-face";

/**
 * One card as a row: its drawn face (colour, last digits, what is owed) at the leading edge, its bill day, due day and
 * where it stands beside it, filling the width from `lg`; stacked on a phone. `children` goes under the details (the
 * limit's use, when the card has a limit to itself). Opens the account.
 */
export function CardTile({ account, today, children }: { account: Account; today: string; children?: ReactNode }) {
  const { mask } = useHideBalance();
  const { billDay, dueDay } = account.card ?? { billDay: null, dueDay: null };
  const status = statusOf(account, today, mask);
  return (
    <li className="min-w-0">
      <Link
        to="/accounts/$accountId"
        params={{ accountId: account.id }}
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
    </li>
  );
}
