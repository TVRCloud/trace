import { TrendingDown, TrendingUp } from "lucide-react";

/** The small arrow beside a week comparison: down is good (income colour), up is not (expense colour, never the only signal). */
export function WeekDirection({ direction }: { direction: "less" | "more" | null }) {
  if (!direction) return null;
  const Icon = direction === "less" ? TrendingDown : TrendingUp;
  return <Icon className={direction === "less" ? "size-4 shrink-0 text-income" : "size-4 shrink-0 text-expense"} aria-hidden="true" />;
}
