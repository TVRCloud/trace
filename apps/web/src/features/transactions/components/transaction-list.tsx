import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import { type Transaction, dayLabel, groupByDay } from "@trace/shared/transactions";
import { DAY_RAIL } from "@/components/layout/list-row-columns";
import { ListGroupHeader } from "@/components/layout/list-group-header";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { TransactionRow } from "./transaction-row";

/**
 * Transactions as one continuous list grouped by day: each day's header (the day on the left, its net on the right,
 * hidden when zero) stays under the top of the window while its rows scroll past. On a wide list the day is a rail
 * beside its rows (title over net), so a day with one row takes one row of height.
 */
export function TransactionList({
  items,
  categories,
  accounts,
  selectedId,
  sendingIds,
  onOpen,
}: {
  items: Transaction[];
  categories: Map<string, Category>;
  accounts: Map<string, Account>;
  selectedId?: string;
  /** Rows with an edit waiting for the connection. */
  sendingIds?: Set<string>;
  onOpen: (t: Transaction) => void;
}) {
  const today = useToday();
  const { mask } = useHideBalance();
  return (
    <div>
      {groupByDay(items).map((day) => (
        <section key={day.date} aria-label={dayLabel(day.date, today)} className={`@3xl:grid ${DAY_RAIL}`}>
          <ListGroupHeader
            title={dayLabel(day.date, today)}
            sticky
            rail
            total={day.net !== 0 ? <span className={day.net > 0 ? "text-income" : undefined}>{mask(signedAmount(day.net > 0 ? "income" : "expense", Math.abs(day.net)))}</span> : undefined}
          />
          <ul>
            {day.items.map((t) => (
              <TransactionRow key={t.id} transaction={t} category={categories.get(t.categoryId ?? "")} accounts={accounts} selected={t.id === selectedId} sending={sendingIds?.has(t.id)} onOpen={() => onOpen(t)} />
            ))}
          </ul>
        </section>
      ))}
    </div>
  );
}
