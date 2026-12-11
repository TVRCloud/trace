import { formatMoney } from "@trace/shared/money";
import { cardFigureText } from "@trace/shared/money-display";

/**
 * What a card will start at, under its form field: "₹2,500 owed · ₹27,500 available", "₹0 owed", "₹500 in credit".
 * Available is the limit less what is owed, never more than the limit (money in credit doesn't add to it) and never
 * below zero: the same rule as the API and Android.
 */
export function cardStartPreview(owed: number, limit: number | null): string {
  const figure = owed < 0 ? cardFigureText(-owed, { whole: true }) : `${formatMoney(owed, { whole: true })} owed`;
  return limit ? `${figure} · ${formatMoney(Math.max(0, limit - Math.max(owed, 0)), { whole: true })} available` : figure;
}
