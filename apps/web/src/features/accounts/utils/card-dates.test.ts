import { describe, expect, it } from "vitest";
import { dueIn, daysUntilDay } from "./card-dates";

describe("daysUntilDay", () => {
  it("counts to a later day this month", () => expect(daysUntilDay(20, "2026-12-14")).toBe(6));
  it("is 0 on the day itself", () => expect(daysUntilDay(14, "2026-12-14")).toBe(0));
  it("rolls to next month once the day has passed", () => expect(daysUntilDay(5, "2026-12-14")).toBe(22));
  it("uses the last day of a short month", () => expect(daysUntilDay(31, "2026-02-10")).toBe(18));
});

describe("dueIn", () => {
  it("words the days", () => {
    expect(dueIn(0)).toBe("Due today");
    expect(dueIn(1)).toBe("Due tomorrow");
    expect(dueIn(6)).toBe("Due in 6 days");
  });
});
