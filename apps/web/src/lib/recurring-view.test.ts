import type { RecurringSeries } from "@trace/shared/recurring";
import { describe, expect, it } from "vitest";
import { autoPostText, dueDayText, dueThisWeek, groupSeries, scheduleText } from "./recurring-view";

const base: RecurringSeries = {
  id: "a",
  type: "expense",
  amount: 100,
  accountId: "x",
  toAccountId: null,
  categoryId: "c",
  payee: null,
  note: null,
  every: 1,
  unit: "month",
  startDate: "2026-01-01",
  endDate: null,
  nextDue: "2026-12-20",
  autoPost: false,
  paused: false,
  createdAt: 0,
  updatedAt: 0,
};
const s = (id: string, over: Partial<RecurringSeries>): RecurringSeries => ({ ...base, id, ...over });
const TODAY = "2026-12-09";

describe("recurring view", () => {
  it("words the schedule", () => {
    expect(scheduleText(base, TODAY)).toBe("Every month · next 20 Dec");
    expect(scheduleText(s("b", { every: 2, unit: "week", nextDue: TODAY }), TODAY)).toBe("Every 2 weeks · due today");
    expect(scheduleText(s("b", { nextDue: "2026-12-01" }), TODAY)).toBe("Every month · was due 1 Dec");
    expect(scheduleText(s("b", { nextDue: null }), TODAY)).toBe("Every month · ended");
    expect(scheduleText(s("b", { nextDue: "2027-01-01" }), TODAY)).toBe("Every month · next 1 Jan 2027");
  });
  it("words auto-post and days", () => {
    expect(autoPostText({ autoPost: true })).toBe("Adds itself");
    expect(autoPostText({ autoPost: false })).toBe("Waits for you");
    expect(dueDayText("2026-12-10", TODAY)).toBe("Tomorrow");
    expect(dueDayText(TODAY, TODAY)).toBe("Today");
  });
  it("groups by state, soonest first", () => {
    const g = groupSeries(
      [s("late", { nextDue: "2026-12-30" }), s("soon", { nextDue: "2026-12-12" }), s("due", { nextDue: "2026-12-08" }), s("p", { paused: true }), s("e", { nextDue: null })],
      TODAY,
    );
    expect(g.due.map((x) => x.id)).toEqual(["due"]);
    expect(g.upcoming.map((x) => x.id)).toEqual(["soon", "late"]);
    expect(g.paused.map((x) => x.id)).toEqual(["p"]);
    expect(g.ended.map((x) => x.id)).toEqual(["e"]);
  });
  it("picks what is due this week", () => {
    const items = [s("far", { nextDue: "2026-12-30" }), s("in7", { nextDue: "2026-12-16" }), s("in8", { nextDue: "2026-12-17" }), s("late", { nextDue: "2026-12-01" }), s("p", { paused: true, nextDue: TODAY })];
    expect(dueThisWeek(items, TODAY).map((x) => x.id)).toEqual(["late", "in7"]);
    expect(dueThisWeek(items, TODAY, 7, 1)).toHaveLength(1);
  });
});
