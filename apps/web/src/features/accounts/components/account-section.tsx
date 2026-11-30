import type { Account, CreditLine } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { Plus } from "lucide-react";
import { useState } from "react";
import { AccountRow } from "./account-row";
import type { RowActions } from "./account-row-menu";

/**
 * A titled group of accounts ("What you own", "What you owe") with its total
 * and an add row at the foot, as in the old app. Rows can be dragged into a
 * new order; `onReorder` gets this group's ids in their new order.
 */
export function AccountSection({
  title,
  total,
  accounts,
  actions,
  addLabel,
  onAdd,
  onReorder,
  lines,
}: {
  title: string;
  total: number;
  accounts: Account[];
  actions: RowActions;
  addLabel: string;
  onAdd: () => void;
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
    <section aria-label={title} className="rounded-xl bg-card p-2 ring-1 ring-line2">
      <header className="flex items-baseline justify-between px-3 pt-2 pb-1">
        <h2 className="text-headline">{title}</h2>
        <span className="tabular text-footnote text-ink2">{formatMoney(total, { whole: true })}</span>
      </header>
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
      <button
        type="button"
        onClick={onAdd}
        className="flex min-h-13 w-full items-center gap-3 rounded-lg px-3 text-body text-link outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span className="grid size-10 place-items-center rounded-full bg-card2" aria-hidden="true">
          <Plus className="size-5" />
        </span>
        {addLabel}
      </button>
    </section>
  );
}
