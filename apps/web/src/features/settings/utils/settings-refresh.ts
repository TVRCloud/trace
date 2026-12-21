import type { UpdateSettingsInput } from "@trace/shared/settings";

/**
 * The queries a settings change moves, and only those (performance rule 1).
 * Settings itself is set from the API's answer, not refetched.
 * - Currency, time zone and week start: every total counted by day, week or
 *   month (Overview, budgets, the weekly review, the net worth trend).
 * - Spend limits: only Overview shows them (a daily limit also wins over the plan's per day).
 * - Take-home pay and split: the plan, Overview's Left to spend card and the weekly review's split line.
 */
export function settingsRefreshKeys(input: UpdateSettingsInput): string[][] {
  const keys: string[][] = [];
  if (input.baseCurrency !== undefined || input.timezone !== undefined || input.weekStartsOn !== undefined) {
    keys.push(["overview"], ["budgets"], ["weekly-review"], ["accounts", "net-worth"], ["plan"], ["trends"]);
  }
  const add = (key: string[]) => {
    if (!keys.some((k) => k.join() === key.join())) keys.push(key);
  };
  if (input.dailyLimit !== undefined || input.weeklyLimit !== undefined) add(["overview"]);
  if (input.monthlyIncome !== undefined || input.split !== undefined) {
    add(["plan"]);
    add(["overview"]);
    add(["weekly-review"]);
  }
  return keys;
}
