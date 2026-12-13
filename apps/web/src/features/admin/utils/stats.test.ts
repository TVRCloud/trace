import { describe, expect, it } from "vitest";
import { monthStart, sentThisMonth, unmatchedTotals } from "./stats";

const now = new Date(2026, 11, 14, 12).getTime();
const day = (m: number, d: number) => new Date(2026, m, d, 9).getTime();

describe("stats", () => {
  it("finds the month start", () => {
    expect(monthStart(now)).toBe(new Date(2026, 11, 1).getTime());
  });
  it("counts this month's messages", () => {
    const items = [{ createdAt: day(11, 10) }, { createdAt: day(11, 2) }, { createdAt: day(10, 28) }];
    expect(sentThisMonth(items, now, true)).toEqual({ count: 2, atLeast: false });
  });
  it("is a floor when every loaded message is this month and more exist", () => {
    expect(sentThisMonth([{ createdAt: day(11, 10) }], now, true)).toEqual({ count: 1, atLeast: true });
    expect(sentThisMonth([{ createdAt: day(11, 10) }], now, false)).toEqual({ count: 1, atLeast: false });
    expect(sentThisMonth([], now, false)).toEqual({ count: 0, atLeast: false });
  });
  it("totals unmatched shapes and messages", () => {
    expect(unmatchedTotals([{ count: 4 }, { count: 6 }])).toEqual({ shapes: 2, messages: 10 });
  });
});
