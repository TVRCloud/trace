import { describe, expect, it } from "vitest";
import { addMonths, daysBetween, daysInMonth, eachDay, sameDayLastMonth, startOfMonth, startOfWeek } from "./dates";

describe("dates", () => {
  it("finds the week's first day for any week start", () => {
    // 28 Nov 2026 is a Saturday.
    expect(startOfWeek("2026-11-28", 1)).toBe("2026-11-23");
    expect(startOfWeek("2026-11-28", 0)).toBe("2026-11-22");
    expect(startOfWeek("2026-11-28", 6)).toBe("2026-11-28");
  });

  it("does month maths", () => {
    expect(startOfMonth("2026-11-28")).toBe("2026-11-01");
    expect(daysInMonth("2028-02-10")).toBe(29);
    expect(sameDayLastMonth("2026-03-31")).toBe("2026-02-28");
    expect(addMonths("2026-01", -1)).toBe("2025-12");
    expect(addMonths("2026-11", 2)).toBe("2027-01");
  });

  it("counts and lists days", () => {
    expect(daysBetween("2026-11-01", "2026-11-28")).toBe(28);
    expect(eachDay("2026-11-27", "2026-11-29")).toEqual(["2026-11-27", "2026-11-28", "2026-11-29"]);
  });
});
