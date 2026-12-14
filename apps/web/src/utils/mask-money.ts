/** What a hidden figure shows in place of the amount (Hide balance): the currency sign and dots, never the amount. */
export const HIDDEN_DOTS = "••••";

// An amount as formatMoney writes it: an optional sign, the currency (a symbol, or a code and a space), digits with groups and decimals.
const AMOUNT = /[−+-]?((?:\p{Sc}|[A-Z]{3})\s?)\d[\d,]*(?:\.\d+)?/gu;

/** Replaces every amount in `text` with the sign and dots: "₹1,23,450 left" becomes "₹ •••• left". Counts and dates stay. */
export function maskMoney(text: string): string {
  return text.replace(AMOUNT, (_all, currency: string) => `${currency.trim()} ${HIDDEN_DOTS}`);
}
