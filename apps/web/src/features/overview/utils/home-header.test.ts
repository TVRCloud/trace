import { describe, expect, it } from "vitest";
import { greeting, hourIn } from "./home-header";

describe("home header", () => {
  it("greets by the hour", () => {
    expect(greeting(0)).toBe("Good morning");
    expect(greeting(11)).toBe("Good morning");
    expect(greeting(12)).toBe("Good afternoon");
    expect(greeting(17)).toBe("Good evening");
  });
  it("reads the hour in the given zone, not the device's", () => {
    const now = new Date("2026-12-22T20:30:00Z");
    expect(hourIn("Asia/Kolkata", "Asia/Kolkata", now)).toBe(2);
    expect(hourIn("America/New_York", "Asia/Kolkata", now)).toBe(15);
    expect(hourIn("UTC", "UTC", new Date("2026-12-22T00:10:00Z"))).toBe(0);
  });
  it("falls back to the fallback zone for an unreadable zone", () => {
    expect(hourIn("Not/AZone", "Asia/Kolkata", new Date("2026-12-22T20:30:00Z"))).toBe(2);
  });
});
