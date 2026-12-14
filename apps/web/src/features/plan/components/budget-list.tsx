import type { Budget } from "@trace/shared/budgets";
import type { Category } from "@trace/shared/categories";
import { BudgetRow } from "./budget-row";

/** Budget rows in as many fluid columns as fit, so a wide window is used and no column is narrow. */
export function BudgetList({ budgets, categories, pendingIds, selectedId, onOpen }: { budgets: readonly Budget[]; categories: ReadonlyMap<string, Category>; pendingIds: ReadonlySet<string>; selectedId?: string; onOpen: (budget: Budget) => void }) {
  return (
    <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,22rem),1fr))] gap-x-4 gap-y-0.5">
      {budgets.map((b) => (
        <li key={b.id} className="min-w-0">
          <BudgetRow budget={b} name={categories.get(b.categoryId)?.name ?? "Category"} category={categories.get(b.categoryId)} sending={pendingIds.has(b.id)} selected={b.id === selectedId} onOpen={() => onOpen(b)} />
        </li>
      ))}
    </ul>
  );
}
