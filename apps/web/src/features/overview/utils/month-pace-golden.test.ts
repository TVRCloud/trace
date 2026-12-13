import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { paceWords } from "./hero-text";
import { monthPace } from "./month-pace";

type Case = { name: string; today: string; spent: number; left: number; spentPct: number; tickPct: number; state: string; rupees: number | null; words: string | null };
const golden = JSON.parse(readFileSync(new URL("../../../../../../packages/shared/src/month-pace-golden.json", import.meta.url), "utf8")) as { cases: Case[] };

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
