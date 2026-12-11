import { describe, expect, it } from "vitest";
import { formatMoney } from "./money";
import { cardFigure, cardFigureText } from "./money-display";
import golden from "./money-golden.json";

// The golden file is shared with the Android app: both must show every amount the same way.

describe("money-golden.json", () => {
  it("has enough cases, negative zero among them", () => {
    expect(golden.formatMoney.length + golden.cardFigure.length).toBeGreaterThanOrEqual(40);
    expect(golden.formatMoney.some((c) => Object.is(c.paise, -0))).toBe(true);
  });

  it.each(golden.formatMoney)("formatMoney($paise, whole $whole) is $expected", ({ paise, whole, expected }) => {
    expect(formatMoney(paise, { currency: golden.currency, whole })).toBe(expected);
  });

  it.each(golden.cardFigure)("cardFigure($balance, whole $whole) is $text", ({ balance, whole, amount, state, text }) => {
    expect(cardFigure(balance, { currency: golden.currency, whole })).toEqual({ amount, state });
    expect(cardFigureText(balance, { currency: golden.currency, whole })).toBe(text);
  });
});
