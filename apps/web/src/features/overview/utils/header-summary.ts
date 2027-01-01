import { formatWhole } from "@trace/shared/money";
import type { Overview } from "@trace/shared/overview";

/**
 * The one line under Home's greeting: what waits in Review, else what was spent this month. What is left today is said
 * once, by the ember tile. `mask` hides amounts.
 */
export function homeSummary({ overview, reviewCount, mask }: { overview: Overview; reviewCount: number; mask: (text: string) => string }): string {
  if (reviewCount > 0) return reviewCount === 1 ? "1 payment still needs your check." : `${reviewCount} payments still need your check.`;
  if (overview.month.spent > 0) return `${mask(formatWhole(overview.month.spent))} spent this month.`;
  return "Nothing spent yet this month.";
}
