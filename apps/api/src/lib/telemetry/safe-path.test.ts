import { describe, expect, it } from "vitest";
import { safePath } from "./safe-path";

describe("safePath", () => {
  it("hides secrets carried in auth paths", () => {
    expect(safePath("/api/auth/reset-password/abc123")).toBe("/api/auth/reset-password/:token");
    expect(safePath("/api/auth/callback/google?code=x")).toBe("/api/auth/callback/:token");
  });

  it("masks token-like segments anywhere, keeps ids and normal paths", () => {
    expect(safePath("/api/share/Zx8kQ2mN4pR7tV9wY1bC3dF5")).toBe("/api/share/:token");
    expect(safePath("/api/transactions/0193a4b2-7c1d-7e2f-8a3b-4c5d6e7f8a9b")).toBe("/api/transactions/0193a4b2-7c1d-7e2f-8a3b-4c5d6e7f8a9b");
    expect(safePath("/api/auth/sign-in/email?x=1")).toBe("/api/auth/sign-in/email");
  });
});
