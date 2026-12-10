import { describe, expect, it } from "vitest";
import { categoryValuesFrom } from "./category-values";

describe("categoryValuesFrom", () => {
  it("starts a new category with a tag in blue", () => {
    expect(categoryValuesFrom(null)).toEqual({ name: "", icon: "tag", color: "blue" });
  });

  it("takes an existing category's name, icon and colour", () => {
    const c = { id: "c", kind: "expense", name: "Food", icon: "utensils", color: "green", sortOrder: 0, archivedAt: null } as never;
    expect(categoryValuesFrom(c)).toMatchObject({ name: "Food", icon: "utensils", color: "green" });
  });
});
