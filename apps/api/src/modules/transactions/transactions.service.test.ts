import { describe, expect, it } from "vitest";
import { likeTerm } from "./transactions.service";

describe("likeTerm", () => {
  it("wraps the term and escapes wildcards", () => {
    expect(likeTerm("swiggy")).toBe("%swiggy%");
    expect(likeTerm("50%_off\\")).toBe("%50\\%\\_off\\\\%");
  });
});
