import { describe, expect, it } from "vitest";
import { checkName } from "./user-name";

describe("checkName", () => {
  it("refuses a name over 100 characters on sign-up and profile edits", () => {
    const long = "a".repeat(101);
    expect(checkName("/sign-up/email", { name: long })).toEqual({ problem: "[body.name] Keep it under 100 characters." });
    expect(checkName("/update-user", { name: long })).toEqual({ problem: "[body.name] Keep it under 100 characters." });
  });

  it("passes the body on with the name trimmed, other fields kept", () => {
    expect(checkName("/sign-up/email", { name: `  ${"a".repeat(100)}  `, email: "a@b.c" })).toEqual({ body: { name: "a".repeat(100), email: "a@b.c" } });
    expect(checkName("/update-user", { name: " Asha " })).toEqual({ body: { name: "Asha" } });
  });

  it("leaves other paths, bodies without a name, and no body alone", () => {
    expect(checkName("/update-user", { image: null })).toBeNull();
    expect(checkName("/sign-in/email", { name: "a".repeat(500) })).toBeNull();
    expect(checkName("/sign-up/email", undefined)).toBeNull();
  });
});
