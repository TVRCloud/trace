import type { Paise } from "@trace/shared/money";

/**
 * The one line under Home's greeting: how net worth moved in the last 30 days and what waits in Review.
 * "Your net worth grew ₹12,400 in the last 30 days. 4 payments still need your check." Either half can stand alone; with neither, a plain line.
 */
export function homeSummary({ netWorthChange, reviewCount, format }: { netWorthChange: Paise | null; reviewCount: number; format: (p: Paise) => string }): string {
  const parts: string[] = [];
  if (netWorthChange !== null && netWorthChange !== 0) parts.push(`Your net worth ${netWorthChange > 0 ? "grew" : "fell"} ${format(Math.abs(netWorthChange))} in the last 30 days.`);
  if (reviewCount > 0) parts.push(reviewCount === 1 ? "1 payment still needs your check." : `${reviewCount} payments still need your check.`);
  return parts.length ? parts.join(" ") : "Here is how your money looks today.";
}
