import type { Account, CreditLine } from "@trace/shared/accounts";
import { useState } from "react";
import { ListGroupHeader } from "@/components/layout/list-group-header";
import { AccountRow } from "./account-row";
import type { RowActions } from "./account-row-menu";

/**
 * One type of account ("Bank accounts", "Savings", "Credit cards"): a plain heading with its total, then its rows
 * as full-width rows. Rows can be dragged into a new order; `onReorder` gets this group's ids in their new order.
 */
export function AccountSection({
  id,
  title,
  totalText,
  accounts,
  actions,
  onReorder,
  lines,
}: {
  /** The account type, for the heading's id. */
  id: string;
  title: string;
  /** The group total in words ("₹1,200", "₹526 owed"); masked by the caller when balances are hidden. */
  totalText: string;
  accounts: Account[];
  actions: RowActions;
  onReorder: (ids: string[]) => void;
  /** Credit lines by id, so cards on one limit show it together. */
  lines?: ReadonlyMap<string, CreditLine>;
}) {
  const [order, setOrder] = useState<string[] | null>(null);
  const [dragId, setDragId] = useState<string | null>(null);
  const byId = new Map(accounts.map((a) => [a.id, a]));
  const rows = order ? order.map((id) => byId.get(id)).filter((a): a is Account => !!a) : accounts;

  function dragOver(overId: string) {
    if (!dragId || dragId === overId) return;
    const ids = rows.map((a) => a.id);
    const from = ids.indexOf(dragId);
    const to = ids.indexOf(overId);
    ids.splice(to, 0, ...ids.splice(from, 1));
    setOrder(ids);
  }

  function dragEnd() {
    if (order && order.join() !== accounts.map((a) => a.id).join()) onReorder(order);
    setDragId(null);
    setOrder(null);
  }

  return (
    <section aria-labelledby={`accounts-${id}`}>
      <ListGroupHeader id={`accounts-${id}`} title={title} total={totalText} className="pr-15" />
      <ul className="flex flex-col">
        {rows.map((account) => (
          <AccountRow
            key={account.id}
            account={account}
            actions={actions}
            line={account.card ? lines?.get(account.card.creditLineId) : undefined}
            drag={{
              dragging: dragId === account.id,
              onDragStart: (e) => {
                e.dataTransfer.effectAllowed = "move";
                setDragId(account.id);
              },
              onDragOver: (e) => {
                e.preventDefault();
                dragOver(account.id);
              },
              onDragEnd: dragEnd,
            }}
          />
        ))}
      </ul>
    </section>
  );
}
