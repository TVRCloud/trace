import { addDays } from "@trace/shared/accounts";
import { type RecurringSeries, dueState } from "@trace/shared/recurring";

export type BillGroupId = "overdue" | "week" | "month" | "later" | "paused" | "ended";
export type BillGroup = { id: BillGroupId; title: string; items: RecurringSeries[]; /** What you will pay: the expenses' amounts added up. */ total: number };

const TITLES: Record<BillGroupId, string> = { overdue: "Overdue", week: "Next 7 days", month: "Later this month", later: "Later", paused: "Paused", ended: "Ended" };
const ORDER: BillGroupId[] = ["overdue", "week", "month", "later", "paused", "ended"];

/** Where one series sits: overdue (before today), within the next 7 days (today included), the rest of this month, later, paused or ended. */
export function billGroupOf(s: Pick<RecurringSeries, "nextDue" | "paused">, today: string): BillGroupId {
  const state = dueState(s, today);
  if (state !== "due" && state !== "upcoming") return state;
  const due = s.nextDue ?? today;
  if (due < today) return "overdue";
  if (due <= addDays(today, 7)) return "week";
  return due.slice(0, 7) === today.slice(0, 7) ? "month" : "later";
}

/** The bills grouped by when they are due, soonest first; empty groups are left out. */
export function groupBills(items: readonly RecurringSeries[], today: string): BillGroup[] {
  const by = new Map<BillGroupId, RecurringSeries[]>();
  for (const s of items) {
    const id = billGroupOf(s, today);
    by.set(id, [...(by.get(id) ?? []), s]);
  }
  return ORDER.flatMap((id) => {
    const list = by.get(id);
    if (!list) return [];
    if (id !== "paused") list.sort((a, b) => (a.nextDue ?? "").localeCompare(b.nextDue ?? ""));
    return [{ id, title: TITLES[id], items: list, total: list.filter((s) => s.type === "expense").reduce((sum, s) => sum + s.amount, 0) }];
  });
}

const DAYS_PER_MONTH = 30.4375;

/** What one repeat of a series comes to in a month: a weekly bill counts about 4.3 times, a yearly one a twelfth. */
export function monthlyAmount(s: Pick<RecurringSeries, "amount" | "every" | "unit">): number {
  const perMonth = s.unit === "day" ? DAYS_PER_MONTH / s.every : s.unit === "week" ? DAYS_PER_MONTH / (7 * s.every) : s.unit === "month" ? 1 / s.every : 1 / (12 * s.every);
  return Math.round(s.amount * perMonth);
}

/** What repeating spends and income come to in a month, from the series that still repeat (not paused or ended); transfers are left out. */
export function monthlyTotals(groups: readonly BillGroup[]): { spends: number; income: number } {
  let spends = 0;
  let income = 0;
  for (const g of groups) {
    if (g.id === "paused" || g.id === "ended") continue;
    for (const s of g.items) {
      if (s.type === "expense") spends += monthlyAmount(s);
      else if (s.type === "income") income += monthlyAmount(s);
    }
  }
  return { spends, income };
}
