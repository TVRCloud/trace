import { describe, expect, it } from "vitest";
import { withAlpha } from "./with-alpha";

describe("withAlpha", () => {
  it("appends the alpha byte", () => {
    expect(withAlpha("#E58A4B", 0.22)).toBe("#E58A4B38");
    expect(withAlpha("#E58A4B", 1)).toBe("#E58A4Bff");
  });

  it("replaces an existing alpha and clamps", () => {
    expect(withAlpha("#11111329", 0)).toBe("#11111300");
    expect(withAlpha("#111113", 2)).toBe("#111113ff");
  });
});
