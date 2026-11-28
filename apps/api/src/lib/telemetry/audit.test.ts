import { describe, expect, it } from "vitest";
import { auditEventFor } from "./audit";

describe("auditEventFor", () => {
  it("names account events and their outcome", () => {
    expect(auditEventFor("/api/auth/sign-in/email", "POST", 200)).toEqual({ event: "auth.sign_in", outcome: "success", level: "info" });
    expect(auditEventFor("/api/auth/sign-in/email", "POST", 401)).toEqual({ event: "auth.sign_in", outcome: "failure", level: "warn" });
  });

  it("ignores reads and non-audit calls", () => {
    expect(auditEventFor("/api/auth/get-session", "GET", 200)).toBeNull();
    expect(auditEventFor("/api/auth/sign-up/check-email", "POST", 200)).toBeNull();
  });
});
