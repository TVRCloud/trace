import { describe, expect, it } from "vitest";
import { SEARCH_MAX, normalizeTerm, searchTerm } from "./search-term";

describe("search term", () => {
  it("trims and collapses spaces", () => {
    expect(normalizeTerm("  Asha   K ")).toBe("Asha K");
    expect(normalizeTerm("   ")).toBe("");
  });
  it("never goes past what the server accepts", () => {
    expect(normalizeTerm(`${"a".repeat(150)}`)).toHaveLength(SEARCH_MAX);
    expect(normalizeTerm(`${"a".repeat(99)}  b`)).toBe("a".repeat(99));
  });
  it("is empty until it is long enough", () => {
    expect(searchTerm("a")).toBe("");
    expect(searchTerm(" a ")).toBe("");
    expect(searchTerm("as")).toBe("as");
    expect(searchTerm("a", 1)).toBe("a");
  });
});
