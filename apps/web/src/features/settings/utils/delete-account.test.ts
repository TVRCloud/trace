import { describe, expect, it } from "vitest";
import { canDeleteAccount, deleteAccountProblem } from "./delete-account";

describe("canDeleteAccount", () => {
  it("needs the password and the word DELETE", () => {
    expect(canDeleteAccount("secret", "DELETE")).toBe(true);
    expect(canDeleteAccount("", "DELETE")).toBe(false);
    expect(canDeleteAccount("secret", "")).toBe(false);
    expect(canDeleteAccount("secret", "delete")).toBe(false);
    expect(canDeleteAccount("secret", "DELET")).toBe(false);
  });
  it("ignores spaces around the word", () => {
    expect(canDeleteAccount("secret", " DELETE ")).toBe(true);
  });
});

describe("deleteAccountProblem", () => {
  it("puts a wrong password on the password field", () => {
    expect(deleteAccountProblem({ code: "INVALID_PASSWORD", message: "Invalid password", status: 400 })).toEqual({ field: "password", message: "That password isn't right." });
  });
  it("shows the only-admin refusal as it came", () => {
    const message = "You are the only admin.";
    expect(deleteAccountProblem({ code: "ONLY_ADMIN", message, status: 403 })).toEqual({ message });
  });
  it("says nothing was deleted when the server cannot be reached", () => {
    expect(deleteAccountProblem(null).message).toContain("nothing was deleted");
    expect(deleteAccountProblem({ status: 0 }).message).toContain("nothing was deleted");
  });
  it("tells a server failure without a body from a dropped connection", () => {
    expect(deleteAccountProblem({ status: 502 }).message).toContain("on our side");
  });
  it("handles rate limiting and unknown failures without leaking details", () => {
    expect(deleteAccountProblem({ code: "RATE_LIMITED", message: "x" }).message).toContain("Too many attempts");
    expect(deleteAccountProblem({ code: "INTERNAL_ERROR", message: "boom: stack" }).message).not.toContain("boom");
  });
});
