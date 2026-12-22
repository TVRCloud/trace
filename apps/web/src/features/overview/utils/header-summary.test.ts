import { describe, expect, it } from "vitest";
import { homeSummary } from "./header-summary";

const format = (p: number) => `₹${p / 100}`;

describe("homeSummary", () => {
  it("joins the net worth move and the review count", () => {
    expect(homeSummary({ netWorthChange: 1_240_000, reviewCount: 4, format })).toBe("Your net worth grew ₹12400 in the last 30 days. 4 payments still need your check.");
  });
  it("says fell for a loss and the singular for one payment", () => {
    expect(homeSummary({ netWorthChange: -500, reviewCount: 1, format })).toBe("Your net worth fell ₹5 in the last 30 days. 1 payment still needs your check.");
  });
  it("stands on either half, or says something plain", () => {
    expect(homeSummary({ netWorthChange: null, reviewCount: 2, format })).toBe("2 payments still need your check.");
    expect(homeSummary({ netWorthChange: 100, reviewCount: 0, format })).toBe("Your net worth grew ₹1 in the last 30 days.");
    expect(homeSummary({ netWorthChange: 0, reviewCount: 0, format })).toBe("Here is how your money looks today.");
  });
});
