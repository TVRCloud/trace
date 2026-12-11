import { describe, expect, it } from "vitest";
import { categoryInput, categoryValuesFrom } from "./category-values";

describe("categoryValuesFrom", () => {
  it("starts a new category with a tag in blue", () => {
    expect(categoryValuesFrom(null)).toEqual({ name: "", icon: "tag", color: "blue", bucket: null });
  });

  it("takes an existing category's name, icon and colour", () => {
    const c = { id: "c", kind: "expense", name: "Food", icon: "utensils", color: "green", sortOrder: 0, archivedAt: null, bucket: "want" } as never;
    expect(categoryValuesFrom(c)).toMatchObject({ name: "Food", icon: "utensils", color: "green", bucket: "want" });
  });
});

describe("categoryInput", () => {
  const values = { name: "Rent", icon: "home" as const, color: "indigo" as const, bucket: "need" as const };
  it("sends the bucket for a spending category", () => expect(categoryInput(values, "expense")).toEqual(values));
  it("leaves the bucket out for an income category", () => expect(categoryInput(values, "income")).toEqual({ name: "Rent", icon: "home", color: "indigo" }));
});
