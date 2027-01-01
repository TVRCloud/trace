import { describe, expect, it } from "vitest";
import { type FirstStepsFacts, firstStepsState } from "./first-steps";

const facts = (f: Partial<FirstStepsFacts> = {}): FirstStepsFacts => ({ hidden: false, hasAccount: true, income: 5_000_000, firstDate: "2026-12-01", today: "2026-12-22", loading: false, ...f });

describe("firstStepsState", () => {
  it("takes the place of the panels while there is no payment", () => {
    expect(firstStepsState(facts({ hasAccount: false, income: null, firstDate: null }))).toBe("start");
    expect(firstStepsState(facts({ firstDate: null }))).toBe("start");
  });
  it("sits above the panels with a payment but no account", () => {
    expect(firstStepsState(facts({ hasAccount: false, firstDate: "2026-01-01" }))).toBe("above");
  });
  it("asks for the missing pay only while the first payment is at most 30 days old", () => {
    expect(firstStepsState(facts({ income: null, firstDate: "2026-11-22" }))).toBe("above");
    expect(firstStepsState(facts({ income: null, firstDate: "2026-11-21" }))).toBe("none");
  });
  it("never shows for anyone else, or once hidden", () => {
    expect(firstStepsState(facts())).toBe("none");
    expect(firstStepsState(facts({ hidden: true, hasAccount: false, firstDate: null }))).toBe("none");
  });
  it("rules an established person out before every fact has loaded", () => {
    expect(firstStepsState(facts({ income: undefined, firstDate: "2026-01-01", loading: true }))).toBe("none");
  });
  it("waits for the facts, and claims nothing when one could not load", () => {
    for (const missing of [{ hasAccount: undefined }, { income: undefined, firstDate: null }, { firstDate: undefined }]) {
      expect(firstStepsState(facts({ ...missing, loading: true }))).toBe("pending");
      expect(firstStepsState(facts(missing))).toBe("none");
    }
  });
});
