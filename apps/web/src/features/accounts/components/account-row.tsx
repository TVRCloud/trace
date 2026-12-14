import { Link } from "@tanstack/react-router";
import { type Account, accountListSubtitle, accountOwes, belowZero } from "@trace/shared/accounts";
import { cardFigure, cardNote, signedMoney } from "@trace/shared/money-display";
import { GripVertical } from "lucide-react";
import type { DragEvent } from "react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { cn } from "@/lib/utils";
import { AccountIcon } from "@/components/brand/account-icon";
import { AccountRowMenu, type RowActions } from "./account-row-menu";
import type { CreditLine } from "@trace/shared/accounts";
import { CardUsageBar } from "./card-usage-bar";

/** Balance colour: a card in credit is income-coloured, money below zero is expense-coloured, the rest plain ink. */
function balanceTone(account: Account): string {
  if (accountOwes(account) && account.balance > 0) return "text-income";
  if (belowZero(account)) return "text-expense";
  return "text-ink";
}

/** The right-hand figure: a card says what it is ("₹262 owed", "₹12,190 in credit", "Nothing owed"); others are signed. */
function balanceFigure(account: Account): { amount: string | null; note: string | null } {
  if (account.type !== "credit_card") return { amount: signedMoney(account.balance), note: belowZero(account) ? "Below zero" : null };
  const figure = cardFigure(account.balance, { whole: true });
  return figure.state === "settled" ? { amount: null, note: "Nothing owed" } : { amount: figure.amount, note: cardNote(figure.state) };
}

type DragProps = {
  onDragStart: (e: DragEvent) => void;
  onDragOver: (e: DragEvent) => void;
  onDragEnd: () => void;
  dragging: boolean;
};

/**
 * One account: tinted icon, name, kind (plus last digits), balance. A card shows what it is ("owed", "in
 * credit"); a bank account below zero shows its minus and "Below zero". Cards show how much of the limit is
 * used, or a nudge to add it. Opens the account; the menu holds the rest.
 */
export function AccountRow({ account, actions, drag, line }: { account: Account; actions: RowActions; drag?: DragProps; line?: CreditLine }) {
  const { mask } = useHideBalance();
  const { amount: shown, note } = balanceFigure(account);
  const amount = shown ? mask(shown) : null;
  const limit = account.type === "credit_card" ? account.card?.creditLimit : null;
  // Cards on one limit show the limit's total use, not just this card's.
  const others = line?.shared ? line.cards.filter((c) => c.id !== account.id) : [];
  // An edit saved on this device, waiting for the connection (issue #56).
  const sending = usePendingWrites("account").pendingIds.has(account.id);
  return (
    <li
      draggable={!!drag}
      onDragStart={drag?.onDragStart}
      onDragOver={drag?.onDragOver}
      onDragEnd={drag?.onDragEnd}
      className={cn("group relative flex items-center gap-1 rounded-lg transition-opacity", drag?.dragging && "opacity-40")}
    >
      {drag ? (
        <GripVertical className="hidden size-4 shrink-0 cursor-grab text-ink3 opacity-0 group-hover:opacity-100 md:block" aria-hidden="true" />
      ) : null}
      <Link
        to="/accounts/$accountId"
        params={{ accountId: account.id }}
        className="flex min-h-15 min-w-0 flex-1 items-center gap-3 rounded-lg px-3 py-2.5 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <AccountIcon account={account} />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-body font-medium">{account.name}</span>
          {belowZero(account) ? <span className="sr-only">Below zero, check its opening balance.</span> : null}
          <span className="block truncate text-footnote text-ink2">{sending ? "Sending…" : accountListSubtitle(account)}</span>
          {limit ? (
            <span className="mt-2 block max-w-xl">
              <CardUsageBar balance={line ? -line.used : account.balance} limit={limit} compact across={line?.shared ? line.cards.length : 1} />
              {others.length ? <span className="mt-1 block truncate text-caption text-ink2">Shares its limit with {others.map((c) => c.name).join(", ")}</span> : null}
            </span>
          ) : account.type === "credit_card" ? (
            <span className="mt-0.5 block text-caption text-link">Add the limit and bill day</span>
          ) : null}
        </span>
        <span className="flex shrink-0 flex-col items-end self-start pt-0.5">
          {amount ? <span className={cn("tabular text-headline", balanceTone(account))}>{amount}</span> : null}
          {note ? <span className={cn("text-caption", amount ? "text-ink2" : "text-footnote text-ink2")}>{note}</span> : null}
        </span>
      </Link>
      <AccountRowMenu account={account} actions={actions} />
    </li>
  );
}
