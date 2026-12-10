import { describe, expect, it } from "vitest";
import { limitErrorsFromIssues, limitFromText, parseLimits } from "./spend-limits";

describe("limitFromText", () => {
  it("clears on empty, rejects zero and junk", () => {
    expect(limitFromText("  ")).toBeNull();
    expect(limitFromText("0")).toBeUndefined();
    expect(limitFromText("500")).toBe(50_000);
  });
});

describe("parseLimits", () => {
  it("returns both limits when both are fine", () => {
    expect(parseLimits("500", "")).toEqual({ ok: true, input: { dailyLimit: 50_000, weeklyLimit: null } });
  });

  it("puts the error under the field that needs it", () => {
    const result = parseLimits("500", "0");
    expect(result.ok).toBe(false);
    if (!result.ok) expect(Object.keys(result.errors)).toEqual(["weeklyLimit"]);
  });
});

describe("limitErrorsFromIssues", () => {
  it("keeps only the limit fields, first message each", () => {
    expect(
      limitErrorsFromIssues([
        { path: "dailyLimit", message: "Too big" },
        { path: "dailyLimit", message: "Other" },
        { path: "timezone", message: "x" },
      ]),
    ).toEqual({ dailyLimit: "Too big" });
  });
});
