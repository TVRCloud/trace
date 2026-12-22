import type { AccountType } from "@trace/shared/accounts";

/** The look of an account's drawn card: a bank or savings account dark with an ember glow, a credit card in the ember, everything else light. */
export type CardLook = "dark" | "ember" | "light";

export function cardLook(type: AccountType): CardLook {
  return type === "savings" || type === "bank" ? "dark" : type === "credit_card" ? "ember" : "light";
}

/** The small card swatch beside an account's name (Tailwind classes from tokens). */
export const SWATCH_CLASS: Record<CardLook, string> = {
  dark: "bg-gradient-to-br from-face-dark-start to-face-dark-end ring-1 ring-inset ring-fixed-white/20",
  ember: "bg-gradient-to-br from-ember-start to-ember-end",
  light: "bg-gradient-to-br from-face-light-start to-face-light-end",
};

/** The tag after the name: what kind of account it is, in a word. */
export function kindTag(type: AccountType): string {
  return type === "credit_card" ? "Owed" : type === "savings" ? "Savings" : type === "bank" ? "Bank" : type === "cash" ? "Cash" : type === "wallet" ? "Wallet" : "Invested";
}
