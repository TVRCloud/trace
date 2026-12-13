import { describe, expect, it } from "vitest";
import { type Category, DEFAULT_CATEGORIES, pickable } from "./categories";
import { createCategorySchema } from "./categories-schemas";

describe("categories", () => {
  it("has unique default names per kind", () => {
    const keys = DEFAULT_CATEGORIES.map((c) => `${c.kind}:${c.name.toLowerCase()}`);
    expect(new Set(keys).size).toBe(keys.length);
  });

  it("fills icon, colour and bucket on create", () => {
    const id = "0195f3a0-0000-7000-8000-000000000000";
    expect(createCategorySchema.parse({ id, kind: "expense", name: " Pets " })).toEqual({ id, kind: "expense", name: "Pets", icon: "tag", color: "graphite", bucket: null });
  });

  it("takes a bucket only on a spending category", () => {
    const id = "0195f3a0-0000-7000-8000-000000000000";
    expect(createCategorySchema.parse({ id, kind: "expense", name: "Rent", bucket: "need" }).bucket).toBe("need");
    const income = createCategorySchema.safeParse({ id, kind: "income", name: "Bonus", bucket: "want" });
    expect(income.success).toBe(false);
    expect(income.error?.issues[0]?.path).toEqual(["bucket"]);
  });

  it("gives every default spending category a bucket except Other, and none to income", () => {
    const of = (name: string) => DEFAULT_CATEGORIES.find((c) => c.name === name)?.bucket;
    expect(of("Rent")).toBe("need");
    expect(of("Food")).toBe("want");
    expect(of("Investments")).toBe("savings");
    expect(of("EMI")).toBe("need");
    expect(of("Other")).toBeNull();
    expect(DEFAULT_CATEGORIES.filter((c) => c.kind === "income").every((c) => c.bucket === null)).toBe(true);
  });

  it("lists live categories of one kind in order", () => {
    const c = (id: string, kind: Category["kind"], sortOrder: number, archivedAt: number | null = null): Category => ({
      id, kind, name: id, icon: "tag", color: "graphite", sortOrder, archivedAt,
    });
    expect(pickable([c("b", "expense", 2), c("a", "expense", 1), c("x", "income", 0), c("z", "expense", 0, 5)], "expense").map((x) => x.id)).toEqual(["a", "b"]);
  });
});
