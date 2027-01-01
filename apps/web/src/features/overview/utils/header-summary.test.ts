import type { Overview } from "@trace/shared/overview";
import { describe, expect, it } from "vitest";
import { homeSummary } from "./header-summary";

const overview = (spent = 6_140_000): Overview => ({ month: { spent }, plan: { leftToday: 124_000 } }) as unknown as Overview;
const same = (t: string) => t;

describe("homeSummary", () => {
  it("says what waits in Review first", () => {
    expect(homeSummary({ overview: overview(), reviewCount: 4, mask: same })).toBe("4 payments still need your check.");
    expect(homeSummary({ overview: overview(), reviewCount: 1, mask: same })).toBe("1 payment still needs your check.");
  });
  it("else says what was spent this month, never today's figure", () => {
    expect(homeSummary({ overview: overview(), reviewCount: 0, mask: same })).toBe("₹61,400 spent this month.");
    expect(homeSummary({ overview: overview(0), reviewCount: 0, mask: same })).toBe("Nothing spent yet this month.");
  });
  it("masks the amount when hidden", () => {
    expect(homeSummary({ overview: overview(), reviewCount: 0, mask: () => "•••••" })).toBe("••••• spent this month.");
  });
});
