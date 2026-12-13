import { describe, expect, it } from "vitest";
import { dayNow, msUntilNextDay } from "./today";

describe("dayNow", () => {
  it("is the day in the zone, not the UTC day", () => {
    // 20:00 UTC on 12 Dec is 01:30 on 13 Dec in Kolkata.
    expect(dayNow("Asia/Kolkata", "Asia/Kolkata", new Date("2026-12-12T20:00:00Z"))).toBe("2026-12-13");
    expect(dayNow("UTC", "Asia/Kolkata", new Date("2026-12-12T20:00:00Z"))).toBe("2026-12-12");
  });

  it("rolls over at IST midnight", () => {
    expect(dayNow("Asia/Kolkata", "Asia/Kolkata", new Date("2026-12-12T18:29:59Z"))).toBe("2026-12-12");
    expect(dayNow("Asia/Kolkata", "Asia/Kolkata", new Date("2026-12-12T18:30:00Z"))).toBe("2026-12-13");
  });

  it("uses the fallback zone for a zone it can't read", () => {
    expect(dayNow("Not/AZone", "Asia/Kolkata", new Date("2026-12-12T20:00:00Z"))).toBe("2026-12-13");
  });
});

describe("msUntilNextDay", () => {
  it("counts down to midnight in the zone when it is near", () => {
    // 23:59:30 IST: 30 s to go (plus slack).
    expect(msUntilNextDay("Asia/Kolkata", new Date("2026-12-12T18:29:30Z"))).toBe(30_050);
  });

  it("is capped at an hour so a clock or daylight change is caught", () => {
    expect(msUntilNextDay("Asia/Kolkata", new Date("2026-12-12T06:00:00Z"))).toBe(3_600_000);
  });

  it("never fires in a tight loop", () => {
    expect(msUntilNextDay("Asia/Kolkata", new Date("2026-12-12T18:29:59.999Z"))).toBeGreaterThanOrEqual(1000);
  });
});
