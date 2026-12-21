import { formatMoney } from "@trace/shared/money";

/** "December · spent ₹13,061 · received ₹62,000" for the page header, from the overview's month. */
export function monthSubtitle(today: string, month: { spent: number; income: number }): string {
  const name = new Intl.DateTimeFormat("en-IN", { month: "long", timeZone: "UTC" }).format(new Date(`${today.slice(0, 7)}-01T00:00:00Z`));
  const whole = (p: number) => formatMoney(p, { whole: true });
  return `${name} · spent ${whole(month.spent)} · received ${whole(month.income)}`;
}
