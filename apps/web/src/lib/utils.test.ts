import { describe, expect, it } from "vitest";
import { cn } from "./utils";

describe("cn", () => {
  it("keeps a text colour next to a Trace font size", () => {
    expect(cn("text-primary-foreground", "text-subhead")).toBe("text-primary-foreground text-subhead");
    expect(cn("text-ink2", "text-display")).toBe("text-ink2 text-display");
  });

  it("still lets a later font size win", () => {
    expect(cn("text-subhead", "text-label")).toBe("text-label");
  });
});
