import { describe, expect, it } from "vitest";
import { type Category, DEFAULT_CATEGORIES, createCategorySchema, pickable } from "./categories";

describe("categories", () => {
  it("has unique default names per kind", () => {
    const keys = DEFAULT_CATEGORIES.map((c) => `${c.kind}:${c.name.toLowerCase()}`);
    expect(new Set(keys).size).toBe(keys.length);
  });

  it("fills icon and colour on create", () => {
    const id = "0195f3a0-0000-7000-8000-000000000000";
    expect(createCategorySchema.parse({ id, kind: "expense", name: " Pets " })).toEqual({ id, kind: "expense", name: "Pets", icon: "tag", color: "graphite" });
  });

  it("lists live categories of one kind in order", () => {
    const c = (id: string, kind: Category["kind"], sortOrder: number, archivedAt: number | null = null): Category => ({
      id, kind, name: id, icon: "tag", color: "graphite", sortOrder, archivedAt,
    });
    expect(pickable([c("b", "expense", 2), c("a", "expense", 1), c("x", "income", 0), c("z", "expense", 0, 5)], "expense").map((x) => x.id)).toEqual(["a", "b"]);
  });
});
