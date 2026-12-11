import { describe, expect, it } from "vitest";
import { auditEventFor } from "./audit";

describe("auditEventFor", () => {
  it("names account events and their outcome", () => {
    expect(auditEventFor("/api/auth/sign-in/email", "POST", 200)).toEqual({ event: "auth.sign_in", outcome: "success", level: "info" });
    expect(auditEventFor("/api/auth/sign-in/email", "POST", 401)).toEqual({ event: "auth.sign_in", outcome: "failure", level: "warn" });
  });

  it("names the password reset and verification requests", () => {
    expect(auditEventFor("/api/auth/request-password-reset", "POST", 200)?.event).toBe("auth.password_reset_request");
    expect(auditEventFor("/api/auth/reset-password", "POST", 400)).toEqual({ event: "auth.password_reset", outcome: "failure", level: "warn" });
    expect(auditEventFor("/api/auth/send-verification-email", "POST", 429)?.outcome).toBe("failure");
  });

  it("ignores reads and non-audit calls", () => {
    expect(auditEventFor("/api/auth/get-session", "GET", 200)).toBeNull();
    expect(auditEventFor("/api/auth/sign-up/check-email", "POST", 200)).toBeNull();
  });
});
