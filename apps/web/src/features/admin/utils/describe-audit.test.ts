import { describe, expect, it } from "vitest";
import { describeAudit, labelForValue } from "./describe-audit";

describe("describeAudit", () => {
  it("names control changes with readable values", () => {
    expect(describeAudit({ action: "config.change", target: "screenshots_allowed", before: true, after: false })).toBe(
      "Changed Allow screenshots in the app: Allowed → Blocked",
    );
  });

  it("describes other actions and unknown values", () => {
    expect(describeAudit({ action: "step_up.failure", target: null, before: null, after: null })).toBe("Entered a wrong password");
    expect(labelForValue("auth_look", "neon")).toBe("neon");
  });
});
