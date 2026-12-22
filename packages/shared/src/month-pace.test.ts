import { describe, expect, it } from "vitest";
import { monthPace } from "./month-pace";

describe("monthPace", () => {
  it("puts the tick at the end of today by calendar days", () => {
    expect(monthPace("2026-12-18", 0, 1).todayPct).toBeCloseTo((18 / 31) * 100);
    expect(monthPace("2026-02-14", 0, 1).todayPct).toBeCloseTo(50);
  });

  it("fills spent against spent plus left", () => {
    const p = monthPace("2026-12-18", 1_447_000, 1_153_000);
    expect(p.spentPct).toBeCloseTo((14_470 / 26_000) * 100);
    expect(p.state).toBe("under");
  });

  it("is over pace when the fill passes the tick", () => {
    expect(monthPace("2026-12-05", 1_000_000, 500_000).state).toBe("over");
  });

  it("fills the whole track when the month is over", () => {
    expect(monthPace("2026-12-18", 3_000_000, -230_000).spentPct).toBe(100);
    expect(monthPace("2026-12-18", 500_000, -500_000).spentPct).toBe(100);
  });

  it("has no words and an empty track for a zero month, the tick still at today", () => {
    const p = monthPace("2026-12-18", 0, 0);
    expect(p).toMatchObject({ spentPct: 0, state: "none", rupees: null });
    expect(p.todayPct).toBeCloseTo((18 / 31) * 100);
  });
});
