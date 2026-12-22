import { describe, expect, it } from "vitest";
import { meter, resetText } from "./limit-meter";

describe("meter", () => {
  it("fills in proportion, the first fifth lighter", () => {
    expect(meter(65, 100)).toMatchObject({ filled: 26, lightFilled: 8, percent: 65, tone: "warn", over: false });
  });
  it("a started week never reads empty, and nothing spent is empty", () => {
    expect(meter(1, 1000).filled).toBe(1);
    expect(meter(0, 1000).filled).toBe(0);
  });
  it("past the limit fills the meter and turns bad", () => {
    expect(meter(150, 100)).toMatchObject({ filled: 40, over: true, tone: "bad", percent: 150 });
  });
  it("a small spend is quiet", () => {
    expect(meter(10, 100).tone).toBe("quiet");
  });
});

describe("resetText", () => {
  it("counts the days to the next week's first day", () => {
    expect(resetText("2026-12-21", "2026-12-22")).toBe("Resets in 6 days");
    expect(resetText("2026-12-21", "2026-12-27")).toBe("Resets tomorrow");
  });
});
