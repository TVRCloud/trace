import { describe, expect, it } from "vitest";
import { LIVE_MIN_CHARS, SETTINGS_SECTIONS, canSearchLive, filterByName, matchesQuery, normalizeQuery, shortDate, signedAmount, transactionsSearch } from "./palette-search";

describe("normalizeQuery", () => {
  it("trims, collapses spaces and cuts to the API limit", () => {
    expect(normalizeQuery("  big   bazaar ")).toBe("big bazaar");
    expect(normalizeQuery("a".repeat(150))).toHaveLength(100);
  });
});

describe("matchesQuery", () => {
  it("matches everything for empty text", () => {
    expect(matchesQuery("", "Sign out")).toBe(true);
    expect(matchesQuery("   ")).toBe(true);
  });
  it("needs every word, in any field and any case", () => {
    expect(matchesQuery("new exp", "New expense", undefined, "add")).toBe(true);
    expect(matchesQuery("add new", "New expense", "add")).toBe(true);
    expect(matchesQuery("income spend", "New income")).toBe(false);
  });
});

describe("filterByName", () => {
  const rows = [{ n: "HDFC Savings" }, { n: "HDFC Card" }, { n: "Cash" }, { n: "HDFC Salary" }];
  it("keeps order and stops at the limit", () => {
    expect(filterByName(rows, "hdfc", 2, (r) => [r.n]).map((r) => r.n)).toEqual(["HDFC Savings", "HDFC Card"]);
  });
  it("returns nothing when nothing matches", () => {
    expect(filterByName(rows, "zzz", 4, (r) => [r.n])).toEqual([]);
  });
});

describe("live search", () => {
  it("starts from two characters", () => {
    expect(LIVE_MIN_CHARS).toBe(2);
    expect(canSearchLive("a")).toBe(false);
    expect(canSearchLive(" a ")).toBe(false);
    expect(canSearchLive("ab")).toBe(true);
  });
  it("builds the /transactions search params", () => {
    expect(transactionsSearch("  swiggy  ")).toEqual({ q: "swiggy" });
    expect(transactionsSearch("   ")).toEqual({});
  });
});

describe("how a transaction reads", () => {
  it("formats the date", () => {
    expect(shortDate("2026-12-15", "2026-12-21")).toBe("15 Dec");
    expect(shortDate("2025-12-15", "2026-12-21")).toBe("15 Dec 2025");
    expect(shortDate("nope", "2026-12-21")).toBe("nope");
  });
  it("signs the amount by type", () => {
    const money = (p: number) => `₹${p / 100}`;
    expect(signedAmount("expense", 25000, money)).toBe("−₹250");
    expect(signedAmount("income", 25000, money)).toBe("+₹250");
    expect(signedAmount("transfer", 25000, money)).toBe("₹250");
  });
});

describe("settings sections", () => {
  it("have unique ids and labels", () => {
    expect(new Set(SETTINGS_SECTIONS.map((s) => s.id)).size).toBe(SETTINGS_SECTIONS.length);
    expect(new Set(SETTINGS_SECTIONS.map((s) => s.label)).size).toBe(SETTINGS_SECTIONS.length);
  });
});
