import { describe, expect, it } from "vitest";
import { dateEyebrow, greeting, monthName } from "./home-header";

describe("home header", () => {
  it("greets by the hour", () => {
    expect(greeting(0)).toBe("Good morning");
    expect(greeting(11)).toBe("Good morning");
    expect(greeting(12)).toBe("Good afternoon");
    expect(greeting(17)).toBe("Good evening");
  });
  it("writes the date line", () => {
    expect(dateEyebrow("2026-12-14")).toBe("Monday, 14 December");
    expect(dateEyebrow("2026-01-01")).toBe("Thursday, 1 January");
  });
  it("names the month", () => {
    expect(monthName("2026-12-14")).toBe("December");
    expect(monthName("2026-03")).toBe("March");
  });
});
