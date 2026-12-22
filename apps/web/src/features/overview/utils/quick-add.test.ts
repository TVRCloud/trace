import { describe, expect, it } from "vitest";
import { quickAddDefaults } from "./quick-add";

const account = (id: string, archivedAt: number | null = null) => ({ id, archivedAt });

describe("quickAddDefaults", () => {
  it("starts with the first category and the account used last", () => {
    expect(quickAddDefaults([{ id: "c1" }, { id: "c2" }], [account("a1"), account("a2")], "a2")).toEqual({ categoryId: "c1", accountId: "a2" });
  });
  it("falls back to the first live account when the last one is gone or archived", () => {
    expect(quickAddDefaults([{ id: "c1" }], [account("a1", 5), account("a2")], "a1").accountId).toBe("a2");
    expect(quickAddDefaults([{ id: "c1" }], [account("a1")], "zzz").accountId).toBe("a1");
  });
  it("is empty with nothing to pick", () => {
    expect(quickAddDefaults([], [], null)).toEqual({ categoryId: "", accountId: "" });
  });
});
