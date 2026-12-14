import { describe, expect, it } from "vitest";
import { monthSubtitle } from "./month-subtitle";

describe("monthSubtitle", () => {
  it("names the month with what went out and came in", () => {
    expect(monthSubtitle("2026-12-14", { spent: 1306100, income: 6200000 })).toBe("December · spent ₹13,061 · came in ₹62,000");
  });
});
