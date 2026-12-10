import { describe, expect, it } from "vitest";
import { blockedText } from "./blocked-text";

describe("blockedText", () => {
  it("names why the series stopped adding itself", () => {
    expect(blockedText("account")).toBe("Stopped adding itself: its account is archived");
    expect(blockedText("category")).toBe("Stopped adding itself: its category was deleted");
    expect(blockedText("failed")).toBe("Stopped adding itself: the last try failed");
  });

  it("is null for a series that is fine or from an older API", () => {
    expect(blockedText(null)).toBeNull();
    expect(blockedText(undefined)).toBeNull();
  });
});
