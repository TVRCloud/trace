import { describe, expect, it } from "vitest";
import { alreadyApplied, conflictBody, isUniqueError, parseBase } from "./saves";
import { retryAfterSeconds } from "./rate-limit";

describe("parseBase (X-Base-Updated-At)", () => {
  it("is undefined when absent, the number when valid, null when not a whole non-negative number", () => {
    expect(parseBase(undefined)).toBeUndefined();
    expect(parseBase("")).toBeUndefined();
    expect(parseBase("1796878647330")).toBe(1796878647330);
    expect(parseBase("abc")).toBeNull();
    expect(parseBase("1.5")).toBeNull();
    expect(parseBase("-1")).toBeNull();
  });
});

describe("alreadyApplied", () => {
  it("is true only when every sent field already has that value", () => {
    const row = { amount: 900, payee: null, card: { lastFour: "1234" } };
    expect(alreadyApplied({ amount: 900 }, row)).toBe(true);
    expect(alreadyApplied({ amount: 900, payee: null }, row)).toBe(true);
    expect(alreadyApplied({ card: { lastFour: "1234" } }, row)).toBe(true);
    expect(alreadyApplied({ amount: 1200 }, row)).toBe(false);
    expect(alreadyApplied({ archived: true }, row)).toBe(false);
    expect(alreadyApplied({ amount: undefined }, row)).toBe(true);
  });
});

describe("isUniqueError", () => {
  it("spots SQLite's UNIQUE failure in the message or the cause", () => {
    expect(isUniqueError(new Error("D1_ERROR: UNIQUE constraint failed: transactions.id"))).toBe(true);
    expect(isUniqueError(new Error("Failed query", { cause: new Error("UNIQUE constraint failed: budgets.id") }))).toBe(true);
    expect(isUniqueError(new Error("FOREIGN KEY constraint failed"))).toBe(false);
    expect(isUniqueError("UNIQUE constraint failed")).toBe(false);
  });
});

describe("conflictBody", () => {
  it("is the error shape with the current row", () => {
    expect(conflictBody({ id: "x" })).toEqual({ code: "CONFLICT", message: expect.any(String), current: { id: "x" } });
  });
});

describe("retryAfterSeconds", () => {
  it("counts down to the end of the window, never below 1", () => {
    expect(retryAfterSeconds(0, 60_000, 0)).toBe(60);
    expect(retryAfterSeconds(0, 60_000, 59_500)).toBe(1);
    expect(retryAfterSeconds(0, 60_000, 90_000)).toBe(1);
  });
});
