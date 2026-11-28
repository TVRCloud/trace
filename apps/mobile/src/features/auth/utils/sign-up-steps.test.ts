import { describe, expect, it } from "vitest";
import { firstErrorStep, SIGN_UP_STEPS, stepOfField } from "./sign-up-steps";

describe("sign-up steps", () => {
  it("asks name, then email, then password", () => {
    expect(SIGN_UP_STEPS.map((s) => s.field)).toEqual(["name", "email", "password"]);
  });

  it("finds the step for a field; unknown fields land on the last step", () => {
    expect(stepOfField("email")).toBe(1);
    expect(stepOfField("other")).toBe(2);
  });

  it("returns the earliest step with an error", () => {
    expect(firstErrorStep(["password", "email"])).toBe(1);
    expect(firstErrorStep([])).toBeUndefined();
  });
});
