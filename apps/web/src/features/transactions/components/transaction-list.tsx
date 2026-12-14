import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { type Transaction, dayLabel, groupByDay } from "@trace/shared/transactions";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { TransactionRow } from "./transaction-row";

/**
 * Transactions as one continuous list grouped by day: each day's header (the day on the left, its net on the right,
 * hidden when zero) stays under the top of the window while its rows scroll past.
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
    <div className="px-5 pb-2">
      {groupByDay(items).map((day) => (
        <section key={day.date} aria-label={dayLabel(day.date, today)}>
          <header className="sticky top-0 z-10 flex items-baseline justify-between border-b border-line2 bg-card pt-4 pb-2">
            <h2 className="text-footnote font-semibold text-ink2">{dayLabel(day.date, today)}</h2>
            {day.net !== 0 ? (
              <span className={`tabular text-footnote ${day.net > 0 ? "text-income" : "text-ink2"}`}>{mask(`${day.net > 0 ? "+" : "−"}${formatMoney(Math.abs(day.net))}`)}</span>
            ) : null}
          </header>
          <ul className="pt-1">
            {day.items.map((t) => (
              <TransactionRow key={t.id} transaction={t} category={categories.get(t.categoryId ?? "")} accounts={accounts} selected={t.id === selectedId} sending={sendingIds?.has(t.id)} onOpen={() => onOpen(t)} />
            ))}
          </ul>
        </section>
      ))}
    </div>
  );
}
