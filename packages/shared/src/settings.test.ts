import { describe, expect, it } from "vitest";
import { canonicalTimeZone, isTimeZone, timeZoneLabel, timeZones } from "./settings";
import { updateSettingsSchema } from "./settings-schemas";

describe("settings", () => {
  it("knows real time zones", () => {
    expect(isTimeZone("Asia/Kolkata")).toBe(true);
    expect(isTimeZone("Mars/Olympus")).toBe(false);
  });

  it("labels zones by city", () => {
    expect(timeZoneLabel("America/New_York")).toBe("New York (America)");
    expect(timeZoneLabel("UTC")).toBe("UTC");
    expect(canonicalTimeZone("Asia/Calcutta")).toBe("Asia/Kolkata");
    expect(canonicalTimeZone("Europe/Paris")).toBe("Europe/Paris");
  });

  it("lists zones, including the default", () => {
    expect(timeZones()).toContain("Asia/Kolkata");
  });

  it("validates updates", () => {
    expect(updateSettingsSchema.parse({ weekStartsOn: 0 })).toEqual({ weekStartsOn: 0 });
    expect(updateSettingsSchema.safeParse({ timezone: "Nowhere" }).success).toBe(false);
    expect(updateSettingsSchema.safeParse({ baseCurrency: "XYZ" }).success).toBe(false);
    expect(updateSettingsSchema.safeParse({}).success).toBe(false);
  });
});
