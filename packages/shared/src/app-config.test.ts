import { describe, expect, it } from "vitest";
import { DEFAULT_APP_CONFIG, isAppControlKey, parseAppConfig, parseAppControlValue } from "./app-config";

describe("app config", () => {
  it("fills defaults and drops unknown or invalid values", () => {
    expect(parseAppConfig({ auth_look: "sheet", screenshots_allowed: "nope", other: 1 })).toEqual({ auth_look: "sheet", screenshots_allowed: true });
    expect(parseAppConfig(null)).toEqual(DEFAULT_APP_CONFIG);
  });

  it("validates one control's value", () => {
    expect(parseAppControlValue("auth_look", "dark").success).toBe(true);
    expect(parseAppControlValue("auth_look", "neon").success).toBe(false);
    expect(parseAppControlValue("screenshots_allowed", false).success).toBe(true);
  });

  it("knows its keys", () => {
    expect(isAppControlKey("auth_look")).toBe(true);
    expect(isAppControlKey("toString")).toBe(false);
  });
});
