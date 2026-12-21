import { describe, expect, it } from "vitest";
import { changeText, shiftWeek, weekRangeText } from "./review-text";

describe("review text", () => {
  it("words the change", () => {
    expect(changeText(500_00, 700_00, false)).toBe("₹200 less than the week before");
    expect(changeText(900_00, 700_00, true)).toBe("₹200 more than the week before so far");
    expect(changeText(100, 100, false)).toBe("Same as the week before");
    expect(changeText(0, 0, false)).toBe("Nothing spent in either week");
  });
  it("shows the range and shifts weeks", () => {
    expect(weekRangeText("2026-12-07", "2026-12-13", "2026-12-09")).toBe("7 Dec – 13 Dec");
    expect(weekRangeText("2025-12-29", "2026-01-04", "2026-01-05")).toBe("29 Dec 2025 – 4 Jan 2026");
    expect(shiftWeek("2026-12-07", -1)).toBe("2026-11-30");
  });
});
