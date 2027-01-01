import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { describe, expect, it } from "vitest";
import { chosenSplit, groupedRupees, setupFrom, setupWrites, startSplitLine } from "./plan-setup";

const category = (id: string, bucket: Category["bucket"], kind: Category["kind"] = "expense") =>
  ({ id, kind, name: id, icon: "tag", color: "blue", sortOrder: 0, archivedAt: null, bucket }) as Category;
const account = (id: string, type: Account["type"], countsAsSavings: boolean) => ({ id, type, archivedAt: null, countsAsSavings, updatedAt: 7 }) as Account;

const categories = [category("rent", "need"), category("food", "want"), category("other", null), category("salary", null, "income")];
const accounts = [account("ppf", "investment", true), account("sbi", "savings", false), account("hdfc", "bank", false)];
const fresh = { monthlyIncome: null, split: null, dailyLimit: null, weeklyLimit: null };

describe("setupFrom", () => {
  it("starts a first setup on 50/30/20 with each category's bucket and the savings accounts", () => {
    const v = setupFrom(fresh, categories, accounts);
    expect(v.income).toBe("");
    expect(v.choice).toBe("50/30/20");
    expect([...v.buckets]).toEqual([["rent", "need"], ["food", "want"], ["other", null]]);
    expect([...v.savings]).toEqual([["ppf", true], ["sbi", false]]);
  });
  it("keeps a saved setup, split off included", () => {
    const v = setupFrom({ monthlyIncome: 8_800_000, split: null, dailyLimit: null, weeklyLimit: null }, categories, accounts);
    expect(v.income).toBe("88,000");
    expect(v.choice).toBe("off");
  });
});

describe("setupWrites", () => {
  const saved = { settings: fresh, categories, accounts };
  it("sends only what changed", () => {
    const v = setupFrom(fresh, categories, accounts);
    v.income = "88,000";
    v.buckets.set("other", "want");
    v.savings.set("sbi", true);
    v.addDefaults = ["investments"];
    expect(setupWrites(v, saved)).toEqual({
      ok: true,
      writes: {
        settings: { monthlyIncome: 8_800_000, split: { needs: 50, wants: 30, savings: 20 } },
        buckets: { items: [{ id: "other", bucket: "want" }], addDefaults: ["investments"] },
        accounts: [{ id: "sbi", countsAsSavings: true, base: 7 }],
      },
    });
  });
  it("sends nothing when nothing changed", () => {
    const v = setupFrom({ monthlyIncome: 8_800_000, split: { needs: 60, wants: 20, savings: 20 }, dailyLimit: null, weeklyLimit: null }, categories, accounts);
    expect(setupWrites(v, { ...saved, settings: { monthlyIncome: 8_800_000, split: { needs: 60, wants: 20, savings: 20 }, dailyLimit: null, weeklyLimit: null } })).toEqual({ ok: true, writes: { settings: null, buckets: null, accounts: [] } });
  });
  it("an empty take-home uses the average; Don't split turns the split off", () => {
    const v = setupFrom({ monthlyIncome: 8_800_000, split: { needs: 50, wants: 30, savings: 20 }, dailyLimit: null, weeklyLimit: null }, categories, accounts);
    v.income = " ";
    v.choice = "off";
    const r = setupWrites(v, { ...saved, settings: { monthlyIncome: 8_800_000, split: { needs: 50, wants: 30, savings: 20 }, dailyLimit: null, weeklyLimit: null } });
    expect(r.ok && r.writes.settings).toEqual({ monthlyIncome: null, split: null });
  });
  it("says what to fix", () => {
    const v = setupFrom(fresh, categories, accounts);
    v.income = "abc";
    v.choice = "custom";
    v.custom = { needs: "50", wants: "30", savings: "30" };
    expect(setupWrites(v, saved)).toEqual({ ok: false, errors: { income: "Enter your take-home pay, like 88000.", split: "These add up to 110%. Make them add up to 100%." } });
  });
});

describe("own amounts", () => {
  const saved = { settings: fresh, categories, accounts };
  it("sends a changed daily and weekly amount, and clears one", () => {
    const v = setupFrom(fresh, categories, accounts);
    v.daily = "500";
    v.weekly = "3000";
    const r = setupWrites(v, saved);
    expect(r.ok && r.writes.settings).toMatchObject({ dailyLimit: 50_000, weeklyLimit: 300_000 });
    const cleared = setupFrom({ ...fresh, dailyLimit: 50_000 }, categories, accounts);
    cleared.daily = "";
    const c = setupWrites(cleared, { ...saved, settings: { ...fresh, dailyLimit: 50_000 } });
    expect(c.ok && c.writes.settings).toMatchObject({ dailyLimit: null });
  });
  it("rejects zero and junk under their field", () => {
    const v = setupFrom(fresh, categories, accounts);
    v.daily = "0";
    v.weekly = "abc";
    const r = setupWrites(v, saved);
    expect(!r.ok && Object.keys(r.errors).sort()).toEqual(["daily", "weekly"]);
  });
});

describe("chosenSplit and groupedRupees", () => {
  it("reads a preset", () => expect(chosenSplit({ choice: "70/20/10", custom: { needs: "", wants: "", savings: "" } })).toEqual({ ok: true, split: { needs: 70, wants: 20, savings: 10 } }));
  it("groups rupees the Indian way", () => {
    expect(groupedRupees("123450")).toBe("1,23,450");
    expect(groupedRupees("88000.5")).toBe("88,000.5");
    expect(groupedRupees("abc")).toBe("abc");
  });
});

describe("startSplitLine", () => {
  it("names the split a first setup saves when the details are left alone", () => {
    const values = setupFrom(fresh, categories, accounts);
    expect(startSplitLine(values)).toBe("Trace starts with half for needs, 30% for wants and 20% for savings. You can change it any time.");
    const result = setupWrites({ ...values, income: "88000" }, { settings: fresh, categories, accounts });
    expect(result).toEqual({ ok: true, writes: { settings: { monthlyIncome: 8_800_000, split: { needs: 50, wants: 30, savings: 20 } }, buckets: null, accounts: [] } });
  });
  it("follows what was chosen", () => {
    const custom = { needs: "60", wants: "25", savings: "15" };
    expect(startSplitLine({ choice: "custom", custom })).toBe("Trace starts with 60% for needs, 25% for wants and 15% for savings. You can change it any time.");
    expect(startSplitLine({ choice: "off", custom })).toBe("Trace won't split your pay. You can change it any time.");
    expect(startSplitLine({ choice: "custom", custom: { ...custom, savings: "" } })).toBeNull();
  });
});
