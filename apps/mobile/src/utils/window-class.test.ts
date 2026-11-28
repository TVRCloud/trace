import { describe, expect, it } from "vitest";
import { windowClassFor } from "./window-class";

describe("windowClassFor", () => {
  it("splits at 600 and 840", () => {
    expect([windowClassFor(390), windowClassFor(600), windowClassFor(839), windowClassFor(840)]).toEqual([
      "compact",
      "medium",
      "medium",
      "expanded",
    ]);
  });
});
