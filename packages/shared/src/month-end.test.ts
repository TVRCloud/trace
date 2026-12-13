import { describe, expect, it } from "vitest";
import { monthEndToAsk } from "./month-end";

describe("monthEndToAsk", () => {
  it("asks about last month in the first week", () => {
    expect(monthEndToAsk("2027-01-03", null)).toBe("2026-12");
    expect(monthEndToAsk("2026-12-07", null)).toBe("2026-11");
  });
  it("stops after the first week", () => expect(monthEndToAsk("2026-12-08", null)).toBeNull());
  it("stops after Not now for that month", () => {
    expect(monthEndToAsk("2026-12-02", "2026-11")).toBeNull();
    expect(monthEndToAsk("2027-01-02", "2026-11")).toBe("2026-12");
  });
});
