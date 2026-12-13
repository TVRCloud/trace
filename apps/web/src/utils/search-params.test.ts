import { describe, expect, it } from "vitest";
import { optionalDate, optionalText } from "./search-params";

describe("optionalText", () => {
  it("keeps text and turns numbers into text", () => {
    expect(optionalText("abc")).toBe("abc");
    expect(optionalText(5)).toBe("5");
  });

  it("drops anything else", () => {
    for (const v of [undefined, null, "", {}, [], true, Number.NaN]) expect(optionalText(v)).toBeUndefined();
  });
});

describe("optionalDate", () => {
  it("keeps a date and drops anything else", () => {
    expect(optionalDate("2026-12-13")).toBe("2026-12-13");
    for (const v of ["2026-12-1", "13-12-2026", "x", 20261213, undefined, null]) expect(optionalDate(v)).toBeUndefined();
  });
});
