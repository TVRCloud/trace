import type { Account } from "@trace/shared/accounts";
import { localDate } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import { type Transaction, dayLabel, groupByDay } from "@trace/shared/transactions";
import { TransactionRow } from "./transaction-row";

/** Transactions grouped by day (old DayHeader with the day's net on the right, hidden when zero). */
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
  const today = localDate();
  return (
    <div className="flex flex-col gap-3">
      {groupByDay(items).map((day) => (
        <section key={day.date} aria-label={dayLabel(day.date, today)} className="rounded-xl bg-card p-2 ring-1 ring-line2">
          <header className="flex items-baseline justify-between px-3 pt-1.5 pb-1">
            <h2 className="text-subhead text-ink2">{dayLabel(day.date, today)}</h2>
            {day.net !== 0 ? (
              <span className={`tabular text-footnote ${day.net > 0 ? "text-income" : "text-ink2"}`}>
                {day.net > 0 ? "+" : "−"}
                {formatMoney(Math.abs(day.net))}
              </span>
            ) : null}
          </header>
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
