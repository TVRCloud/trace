import type { Budget } from "@trace/shared/budgets";
import { describe, expect, it } from "vitest";
import { bucketChanges, budgetsByBucket, categoriesByBucket, missingPlanDefaults, savingsCandidates } from "./plan-buckets";

const cat = (id: string, bucket: "need" | "want" | "savings" | null, extra: { kind?: "expense" | "income"; archivedAt?: number | null; sortOrder?: number } = {}) => ({
  id,
  name: id,
  bucket,
  kind: extra.kind ?? ("expense" as const),
  archivedAt: extra.archivedAt ?? null,
  sortOrder: extra.sortOrder ?? 0,
});

describe("categoriesByBucket", () => {
  it("groups live expense categories by bucket, not sorted last", () => {
    const groups = categoriesByBucket([cat("rent", "need", { sortOrder: 2 }), cat("food", "want"), cat("other", null), cat("bills", "need", { sortOrder: 1 }), cat("salary", null, { kind: "income" }), cat("old", "want", { archivedAt: 1 })]);
    expect(groups.map((g) => [g.bucket, g.items.map((c) => c.id)])).toEqual([
      ["need", ["bills", "rent"]],
      ["want", ["food"]],
      ["savings", []],
      [null, ["other"]],
    ]);
  });
  it("treats a category from before buckets as not sorted", () => {
    expect(categoriesByBucket([{ id: "x", kind: "expense", archivedAt: null, sortOrder: 0 }])[3]?.items).toHaveLength(1);
  });
});

describe("budgetsByBucket", () => {
  const b = (id: string, categoryId: string) => ({ id, categoryId }) as Budget;
  it("groups budgets by their category's bucket and leaves out empty groups", () => {
    const cats = new Map([["rent", { id: "rent", bucket: "need" as const }], ["food", { id: "food", bucket: "want" as const }]]);
    const groups = budgetsByBucket([b("1", "food"), b("2", "rent"), b("3", "gone")], cats);
    expect(groups.map((g) => [g.bucket, g.budgets.map((x) => x.id)])).toEqual([
      ["need", ["2"]],
      ["want", ["1"]],
      [null, ["3"]],
    ]);
  });
});

describe("bucketChanges", () => {
  it("sends only the categories whose bucket moved", () => {
    const before = new Map<string, "need" | "want" | "savings" | null>([["a", "need"], ["b", null], ["c", "want"]]);
    const after = new Map<string, "need" | "want" | "savings" | null>([["a", "need"], ["b", "want"], ["c", null], ["d", "savings"]]);
    expect(bucketChanges(before, after)).toEqual([
      { id: "b", bucket: "want" },
      { id: "c", bucket: null },
      { id: "d", bucket: "savings" },
    ]);
  });
});

describe("savingsCandidates", () => {
  it("offers live savings and investment accounts, and any already counted", () => {
    const list = [
      { id: "s", type: "savings" as const, archivedAt: null },
      { id: "i", type: "investment" as const, archivedAt: null },
      { id: "b", type: "bank" as const, archivedAt: null, countsAsSavings: true },
      { id: "w", type: "wallet" as const, archivedAt: null },
      { id: "a", type: "savings" as const, archivedAt: 5 },
      { id: "c", type: "credit_card" as const, archivedAt: null, countsAsSavings: true },
    ];
    expect(savingsCandidates(list).map((a) => a.id)).toEqual(["s", "i", "b"]);
  });
});

describe("missingPlanDefaults", () => {
  it("lists Investments and EMI when missing", () => {
    expect(missingPlanDefaults([{ kind: "expense", name: "Food" }]).map((d) => d.name)).toEqual(["Investments", "EMI"]);
  });
  it("matches names in any case, expense categories only", () => {
    expect(missingPlanDefaults([{ kind: "expense", name: "emi " }, { kind: "income", name: "Investments" }]).map((d) => d.name)).toEqual(["Investments"]);
  });
});
