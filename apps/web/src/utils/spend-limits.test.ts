import { describe, expect, it } from "vitest";
import { limitFromText } from "./spend-limits";

describe("limitFromText", () => {
  it("clears on empty, rejects zero and junk", () => {
    expect(limitFromText("  ")).toBeNull();
    expect(limitFromText("0")).toBeUndefined();
    expect(limitFromText("abc")).toBeUndefined();
    expect(limitFromText("500")).toBe(50_000);
  });
});
