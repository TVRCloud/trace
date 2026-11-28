import { describe, expect, it } from "vitest";
import { safeRedirect } from "@/features/auth/utils/safe-redirect";

describe("safeRedirect", () => {
  it("keeps same-site paths", () => {
    expect(safeRedirect("/app?month=2026-11")).toBe("/app?month=2026-11");
  });

  it("refuses other sites and odd values", () => {
    for (const bad of ["https://evil.example", "//evil.example", "/\\evil.example", "app", "", undefined, 42]) {
      expect(safeRedirect(bad)).toBe("/overview");
    }
  });
});
