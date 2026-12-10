import { describe, expect, it } from "vitest";
import { DELETE_ACCOUNT_ERROR, deleteRequestProblem } from "./account-deletion";

describe("deleteRequestProblem", () => {
  it("requires the password on /delete-user", () => {
    expect(deleteRequestProblem("/delete-user", {})).toBe(DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
    expect(deleteRequestProblem("/delete-user", undefined)).toBe(DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
    expect(deleteRequestProblem("/delete-user", { password: "" })).toBe(DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
    expect(deleteRequestProblem("/delete-user", { password: 5 })).toBe(DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
  });
  it("refuses the token flow", () => {
    expect(deleteRequestProblem("/delete-user", { password: "x", token: "t" })).toBe(DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED);
  });
  it("passes a request with a password, and other paths", () => {
    expect(deleteRequestProblem("/delete-user", { password: "x" })).toBeNull();
    expect(deleteRequestProblem("/sign-out", {})).toBeNull();
  });
});
