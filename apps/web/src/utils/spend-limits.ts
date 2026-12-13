import { parseAmount } from "@trace/shared/money";

/** "" clears the limit (null); otherwise paise, or undefined when the text is not an amount above zero. */
export function limitFromText(text: string): number | null | undefined {
  if (!text.trim()) return null;
  const paise = parseAmount(text);
  return paise !== null && paise >= 1 ? paise : undefined;
}
