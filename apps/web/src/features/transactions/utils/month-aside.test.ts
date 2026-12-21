import { describe, expect, it } from "vitest";
import { monthFigures, rankCategories } from "./month-aside";

const cat = (name: string, archivedAt: number | null = null) => ({ name, color: "green" as const, archivedAt });

describe("monthFigures", () => {
  it("gives what is left as received minus spent", () => {
    expect(monthFigures({ spent: 506300, income: 6200000 })).toEqual({ spent: 506300, income: 6200000, difference: 5693700 });
  });
  it("goes negative when more went out", () => {
    expect(monthFigures({ spent: 500, income: 200 }).difference).toBe(-300);
  });
});

describe("rankCategories", () => {
  const categories = new Map([["a", cat("Food")], ["b", cat("Rent")], ["c", cat("Fuel", 1)]]);
  it("sorts biggest first and drops zero", () => {
    const { top, more } = rankCategories([{ categoryId: "a", spent: 100 }, { categoryId: "b", spent: 300 }, { categoryId: "x", spent: 0 }], categories);
    expect(top.map((c) => c.name)).toEqual(["Rent", "Food"]);
    expect(more).toBe(0);
  });
  it("counts and totals what the top leaves out", () => {
    const r = rankCategories([{ categoryId: "a", spent: 5 }, { categoryId: "b", spent: 4 }, { categoryId: "c", spent: 3 }], categories, 1);
    expect(r.top).toHaveLength(1);
    expect(r.more).toBe(2);
    expect(r.moreSpent).toBe(7);
  });
  it("names an unknown category Other and flags archived ones", () => {
    const { top } = rankCategories([{ categoryId: "zz", spent: 9 }, { categoryId: "c", spent: 8 }], categories);
    expect(top.map((c) => [c.name, c.archived])).toEqual([["Other", true], ["Fuel", true]]);
  });
});
