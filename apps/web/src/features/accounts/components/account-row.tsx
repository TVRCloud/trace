import { type Account, accountListSubtitle, accountOwes, atLineBalance, belowZero } from "@trace/shared/accounts";
import { cardFigure, cardNote, signedMoney } from "@trace/shared/money-display";
import { GripVertical } from "lucide-react";
import type { DragEvent } from "react";
import { ListRow, type RowAmount } from "@/components/layout/list-row";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { cn } from "@/lib/utils";
import { AccountIcon } from "@/components/brand/account-icon";
import { AccountRowMenu, type RowActions } from "./account-row-menu";
import type { CreditLine } from "@trace/shared/accounts";
import { CardUsageBar } from "./card-usage-bar";

/**
 * The right-hand figure: a card says what it is ("₹262 owed", "₹12,190 in credit", "Nothing owed"), others are signed.
 * A card in credit is income-coloured, money below zero expense-coloured, "Nothing owed" quiet, the rest plain ink.
 */
function balanceFigure(account: Account): RowAmount & { note?: string } {
  if (account.type !== "credit_card") return { text: signedMoney(account.balance, { whole: true }), tone: belowZero(account) ? "expense" : "ink", note: belowZero(account) ? "Below zero" : undefined };
  const figure = cardFigure(account.balance, { whole: true });
  if (figure.state === "settled") return { text: "Nothing owed", tone: "muted" };
  const note = cardNote(figure.state);
  return { text: note ? `${figure.amount} ${note}` : figure.amount, tone: accountOwes(account) && account.balance > 0 ? "income" : "ink" };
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
  const { note, ...amount } = balanceFigure(atLineBalance(account, line));
  const limit = account.type === "credit_card" ? account.card?.creditLimit : null;
  // Cards on one limit show the limit's total use, not just this card's.
  const others = line?.shared ? line.cards.filter((c) => c.id !== account.id) : [];
  // An edit saved on this device, waiting for the connection (issue #56).
  const sending = usePendingWrites("account").pendingIds.has(account.id);
  const kind = sending ? "Sending…" : accountListSubtitle(account);
  return (
    <li
      draggable={!!drag}
      onDragStart={drag?.onDragStart}
      onDragOver={drag?.onDragOver}
      onDragEnd={drag?.onDragEnd}
      className={cn("group relative flex items-center gap-1 rounded-lg transition-opacity", drag?.dragging && "opacity-40")}
    >
      {drag ? <GripVertical className="hidden size-4 shrink-0 cursor-grab text-ink3 opacity-0 group-hover:opacity-100 md:block" aria-hidden="true" /> : null}
      <ListRow
        className="min-w-0 flex-1"
        to="/accounts/$accountId"
        params={{ accountId: account.id }}
        leading={<AccountIcon account={account} />}
        title={account.name}
        subtitle={kind}
        cells={[kind]}
        meta={note}
        amount={amount}
        trailing={<AccountRowMenu account={account} actions={actions} />}
      >
        {belowZero(account) ? <span className="sr-only">Below zero, check its opening balance.</span> : null}
        {limit ? (
          <span className="mt-2 block max-w-xl">
            <CardUsageBar balance={line ? -line.used : account.balance} limit={limit} compact across={line?.shared ? line.cards.length : 1} />
            {others.length ? <span className="mt-1 block truncate text-footnote text-ink2">Shares its limit and what is owed with {others.map((c) => c.name).join(", ")}</span> : null}
          </span>
        ) : account.type === "credit_card" ? (
          <span className="mt-0.5 block text-footnote text-link">Add the limit and bill day</span>
        ) : null}
      </ListRow>
    </li>
  );
}
