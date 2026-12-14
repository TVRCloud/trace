import { MINUS, type Paise, formatMoney } from "./money";

// How an account's balance reads, the same on every screen and on Android (money-golden.json pins it).
// A credit card's balance is stored below zero when owed (ADR 0024); people never see that sign.

export type MoneyOptions = { currency?: string; whole?: boolean };

/** What a card's balance means: money owed, money paid in beyond the bill, or nothing either way. */
export type CardState = "owed" | "in_credit" | "settled";

export type CardFigure = {
  /** The amount without a sign: "₹22,601". "₹0" when it rounds to zero. */
  amount: string;
  state: CardState;
};

/**
 * A credit card's balance as people read it: the amount without a sign and what it is. Below zero is owed, above
 * zero is in credit, and anything that shows as ₹0 (with `whole`, under 50 paise either way) is settled.
 */
export function cardFigure(balance: Paise, options: MoneyOptions = {}): CardFigure {
  const amount = formatMoney(Math.abs(balance), options);
  if (amount === formatMoney(0, options)) return { amount, state: "settled" };
  return { amount, state: balance < 0 ? "owed" : "in_credit" };
}

/** The word after a card's amount: "owed", "in credit", or null when settled. */
export function cardNote(state: CardState): string | null {
  return state === "owed" ? "owed" : state === "in_credit" ? "in credit" : null;
}

/** A card's figure as one phrase: "₹22,601 owed", "₹500 in credit", "₹0". */
export function cardFigureText(balance: Paise, options: MoneyOptions = {}): string {
  const figure = cardFigure(balance, options);
  const note = cardNote(figure.state);
  return note ? `${figure.amount} ${note}` : figure.amount;
}

/** A non-card balance: signed, with the U+2212 minus only when it really is below zero ("−₹100"), never "−₹0". */
export function signedMoney(balance: Paise, options: MoneyOptions = {}): string {
  return formatMoney(balance, options);
}

/** Any account's balance as one phrase: a card reads "₹22,601 owed", anything else signed. */
export function balanceText(account: { type: string; balance: Paise }, options: MoneyOptions = {}): string {
  return account.type === "credit_card" ? cardFigureText(account.balance, options) : signedMoney(account.balance, options);
}

/**
 * One payment with its direction sign (design.md section 14, never add a sign by hand): "−₹250.00" for an expense
 * (U+2212), "+₹250.00" for income, a transfer unsigned because it only moves money between your own accounts.
 * Anything that shows as zero carries no sign.
 */
export function signedAmount(type: "expense" | "income" | "transfer", amount: Paise, options: MoneyOptions = {}): string {
  const text = formatMoney(Math.abs(amount), options);
  if (type === "transfer" || text === formatMoney(0, options)) return text;
  return `${type === "expense" ? MINUS : "+"}${text}`;
}
