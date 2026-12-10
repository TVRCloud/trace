import { describe, expect, it } from "vitest";
import { DELETE_ACCOUNT_ERROR, deleteRequestProblem, wouldOrphanAdmins } from "./account-deletion";

describe("wouldOrphanAdmins", () => {
  it("refuses the only admin", () => expect(wouldOrphanAdmins("admin", 1)).toBe(true));
  it("refuses when the count is somehow zero", () => expect(wouldOrphanAdmins("admin", 0)).toBe(true));
  it("lets an admin go when another admin exists", () => expect(wouldOrphanAdmins("admin", 2)).toBe(false));
  it("never blocks a normal user", () => {
    expect(wouldOrphanAdmins("user", 1)).toBe(false);
    expect(wouldOrphanAdmins(undefined, 1)).toBe(false);
  });
});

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
