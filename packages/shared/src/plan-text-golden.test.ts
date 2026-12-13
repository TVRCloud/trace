import { describe, expect, it } from "vitest";
import { monthEndToAsk } from "./month-end";
import { breakdownLines, cardDueLines, leftInBudgets, shortList } from "./plan-breakdown";
import { barPercent, splitAmounts, splitChoiceOf, splitLabel } from "./plan-split";
import { basisText, confidenceLine, dayMonth, leftCaption, leftFigure, monthEndText, nextMonthText, overTargetText, perDayText, savingsText, wantsLine, wantsPaceText, weeklySplitText } from "./plan-text";
import golden from "./plan-text-golden.json";

// The golden file is shared with the Android app: both must write the plan's words the same way.

type Fn = (...args: never[]) => unknown;
const fns: Record<string, Fn> = {
  leftFigure, leftCaption, perDayText, nextMonthText, basisText, confidenceLine, wantsLine, wantsPaceText, savingsText, overTargetText,
  weeklySplitText, monthEndText, dayMonth, shortList, monthEndToAsk, splitLabel, splitChoiceOf, splitAmounts, barPercent, leftInBudgets, cardDueLines,
  breakdownLines: (plan: never, names: Record<string, string>) => breakdownLines(plan, (id) => (id ? (names[id] ?? "Category") : "Category")),
};

describe("plan-text-golden.json", () => {
  it("has enough cases and covers every function it names", () => {
    expect(golden.cases.length).toBeGreaterThanOrEqual(40);
    for (const c of golden.cases) expect(fns[c.fn], c.fn).toBeDefined();
  });

  it.each(golden.cases.map((c, i) => ({ ...c, i })))("#$i $fn", ({ fn, args, expected }) => {
    expect((fns[fn] as Fn)(...(args as never[]))).toEqual(expected);
  });
});
