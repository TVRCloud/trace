import { parseAmount } from "@trace/shared/money";

/** "" clears the limit (null); otherwise paise, or undefined when the text is not an amount above zero. */
export function limitFromText(text: string): number | null | undefined {
  if (!text.trim()) return null;
  const paise = parseAmount(text);
  return paise !== null && paise >= 1 ? paise : undefined;
}

export type LimitField = "dailyLimit" | "weeklyLimit";
export type LimitErrors = Partial<Record<LimitField, string>>;

const MESSAGE = "Enter an amount above zero, or leave it empty for no limit";

/** Both limits checked at once: the values to save, or an error under each field that needs one (states.md section 9). */
export function parseLimits(daily: string, weekly: string): { ok: true; input: Record<LimitField, number | null> } | { ok: false; errors: LimitErrors } {
  const dailyLimit = limitFromText(daily);
  const weeklyLimit = limitFromText(weekly);
  const errors: LimitErrors = {};
  if (dailyLimit === undefined) errors.dailyLimit = MESSAGE;
  if (weeklyLimit === undefined) errors.weeklyLimit = MESSAGE;
  if (dailyLimit === undefined || weeklyLimit === undefined) return { ok: false, errors };
  return { ok: true, input: { dailyLimit, weeklyLimit } };
}

/** Maps the API's validation issues to the two fields (paths "dailyLimit", "weeklyLimit"). */
export function limitErrorsFromIssues(issues: { path: string; message: string }[]): LimitErrors {
  const errors: LimitErrors = {};
  for (const issue of issues) {
    const field = issue.path.split(".")[0];
    if ((field === "dailyLimit" || field === "weeklyLimit") && !errors[field]) errors[field] = issue.message;
  }
  return errors;
}
