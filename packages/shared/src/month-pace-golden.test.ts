import { describe, expect, it } from "vitest";
import golden from "./month-pace-golden.json";
import { monthPace, paceWords } from "./month-pace";

// Shared with the Android app (apps/mobile/test/month_pace_golden_test.dart): both give the same track, state and words.
describe("month-pace-golden.json", () => {
  it.each(golden.cases)("$name", (c) => {
    const p = monthPace(c.today, c.spent, c.left);
    expect(p.spentPct).toBeCloseTo(c.spentPct, 3);
    expect(p.todayPct).toBeCloseTo(c.tickPct, 3);
    expect(p.state).toBe(c.state);
    expect(p.rupees).toBe(c.rupees);
    const words = paceWords(p);
    expect(words === null ? null : words.replace(/^₹[\d,]+ /, "")).toBe(c.words);
  });
});
