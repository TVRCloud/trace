import { describe, expect, it } from "vitest";
import { confidenceLine, dayMonth, leftCaption, leftFigure, monthEndText, nextMonthText, overTargetText, perDayText, savingsText, wantsLine, wantsPaceText, weeklySplitText } from "./plan-text";

describe("left to spend words", () => {
  it("shows the figure without a sign and says when it's over", () => {
    expect(leftFigure(1_153_000)).toEqual({ amount: "₹11,530", over: false });
    expect(leftFigure(-230_000)).toEqual({ amount: "₹2,300", over: true });
    expect(leftCaption(1, null)).toBe("Left to spend this month");
    expect(leftCaption(-1, null)).toBe("more than planned this month");
    expect(leftCaption(1, "2026-11")).toBe("Left to spend in November");
  });

  it("gives a per-day figure for the days left", () => {
    expect(perDayText(99_250, 12)).toBe("About ₹993 a day for 12 days");
    expect(perDayText(99_250, 1)).toBe("About ₹993 for today, the last day of the month");
    expect(perDayText(null, 12)).toBeNull();
    expect(nextMonthText(6)).toBe("Next month starts in 6 days.");
    expect(nextMonthText(1)).toBe("Next month starts tomorrow.");
  });
});

describe("confidenceLine", () => {
  const rough = { level: "rough" as const, reasons: [], waitingCount: 0, waitingAmount: 0, unsorted: 0 };
  it("is null when the figure is good", () => expect(confidenceLine({ ...rough, level: "good" })).toBeNull());
  it("puts payments waiting in Review first, with a link", () => {
    expect(confidenceLine({ ...rough, reasons: ["unsorted", "waiting"], waitingCount: 4, waitingAmount: 345_000, unsorted: 10 })).toEqual({ text: "Rough: 4 payments waiting in Review (₹3,450) aren't counted yet", to: "/review" });
    expect(confidenceLine({ ...rough, reasons: ["waiting"], waitingCount: 1 })?.text).toBe("Rough: 1 payment waiting in Review isn't counted yet");
  });
  it("then money not sorted, then the income basis, then a partial month", () => {
    expect(confidenceLine({ ...rough, reasons: ["unsorted", "average"], unsorted: 145_000 })).toEqual({ text: "Rough: ₹1,450 isn't sorted into needs, wants or savings", to: "/categories" });
    expect(confidenceLine({ ...rough, reasons: ["average"] })?.text).toMatch(/average income/);
    expect(confidenceLine({ ...rough, reasons: ["noIncome"] })?.text).toMatch(/budgets only/);
    expect(confidenceLine({ ...rough, reasons: ["partial"] }, "2026-12-18")?.text).toBe("Rough: counted since you started on 18 Dec");
  });
});

describe("split lines", () => {
  it("says what's left of wants, or how far past", () => {
    expect(wantsLine({ target: 2_640_000, spent: 920_000 })).toBe("Wants: ₹17,200 left of ₹26,400");
    expect(wantsLine({ target: 100_000, spent: 220_000 })).toBe("Wants: ₹1,200 more than the ₹1,000 planned");
  });
  it("says how far wants are ahead of pace, when the plan says they are", () => {
    expect(wantsPaceText({ ahead: null })).toBe("Wants are on pace.");
    expect(wantsPaceText({ ahead: 260_000 })).toBe("Wants are ₹2,600 ahead of pace.");
  });
  it("counts savings up to the target", () => {
    expect(savingsText({ target: 1_760_000, saved: 1_200_000, reached: false })).toBe("₹5,600 still to save.");
    expect(savingsText({ target: 1_760_000, saved: 1_800_000, reached: true })).toBe("Savings target reached.");
  });
  it("adds a soft line when budgets pass a bucket's target", () => {
    expect(overTargetText("wants", 2_800_000, 2_640_000, 30)).toBe("Budgets in wants add up to ₹28,000, ₹1,600 more than your 30%.");
    expect(overTargetText("wants", 1_400_000, 2_640_000, 30)).toBeNull();
  });
  it("writes the weekly review's line", () => {
    expect(weeklySplitText({ needs: 320_000, wants: 190_000, wantsShare: 22, planWants: 30 })).toBe("This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%).");
  });
});

describe("month end and dates", () => {
  it("asks about last month's money left", () => expect(monthEndText("2026-11", 620_000)).toBe("November ended with ₹6,200 left. Did you move it to savings?"));
  it("writes days first", () => expect(dayMonth("2027-01-05")).toBe("5 Jan"));
});
