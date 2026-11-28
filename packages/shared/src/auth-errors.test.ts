import { describe, expect, it } from "vitest";
import { authFormErrors } from "./auth-errors";
import { signUpSchema } from "./schemas/auth";

const fields = ["name", "email", "password"] as const;

describe("authFormErrors", () => {
  it("wrong credentials: one form message, no field blamed", () => {
    expect(authFormErrors({ code: "INVALID_EMAIL_OR_PASSWORD", message: "x", status: 401 }, fields)).toEqual({
      fields: {},
      form: "That email and password don't match. Check them and try again.",
    });
  });

  it("existing account: on the email field", () => {
    expect(authFormErrors({ code: "USER_ALREADY_EXISTS", message: "x" }, fields).fields.email).toMatch(/already exists/);
  });

  it("validation issues: each on its field", () => {
    const result = authFormErrors(
      { code: "VALIDATION_ERROR", message: "x", issues: [{ path: "email", message: "Invalid email address" }] },
      fields,
    );
    expect(result).toEqual({ fields: { email: "Invalid email address" } });
  });

  it("rate limited: a form message", () => {
    expect(authFormErrors({ code: "RATE_LIMITED", message: "x" }, fields).form).toMatch(/Too many attempts/);
  });

  it("network failure: a connection message", () => {
    expect(authFormErrors(new TypeError("Failed to fetch"), fields).form).toMatch(/connection/);
  });
});

describe("signUpSchema", () => {
  it("matches the server's password rules", () => {
    expect(signUpSchema.safeParse({ name: "A", email: "a@example.com", password: "123456789" }).success).toBe(false);
    expect(signUpSchema.safeParse({ name: "A", email: "a@example.com", password: "1234567890" }).success).toBe(true);
  });
});

describe("passwordChecks", async () => {
  const { passwordChecks } = await import("./schemas/auth");
  it("ticks each rule as it's met", () => {
    expect(passwordChecks("short", "a@example.com").map((c) => c.met)).toEqual([false, true]);
    expect(passwordChecks("a long enough one", "a@example.com").every((c) => c.met)).toBe(true);
  });
  it("flags a password equal to the email", () => {
    expect(passwordChecks("a@example.com", "A@example.com").find((c) => c.id === "notEmail")?.met).toBe(false);
  });
  it("adds the too-long rule only when it fails", () => {
    expect(passwordChecks("x".repeat(129)).some((c) => c.id === "notTooLong")).toBe(true);
    expect(passwordChecks("x".repeat(20)).some((c) => c.id === "notTooLong")).toBe(false);
  });
});
