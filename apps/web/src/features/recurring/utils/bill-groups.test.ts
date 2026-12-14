import type { RecurringSeries } from "@trace/shared/recurring";
import { describe, expect, it } from "vitest";
import { billGroupOf, groupBills, monthlyAmount, monthlyTotals } from "./bill-groups";

const today = "2026-12-14";
const s = (id: string, nextDue: string | null, extra: Partial<RecurringSeries> = {}) => ({ id, nextDue, paused: false, type: "expense", amount: 1000, ...extra }) as RecurringSeries;

describe("billGroupOf", () => {
  it("sorts by when the bill is due", () => {
    expect(billGroupOf(s("a", "2026-12-13"), today)).toBe("overdue");
    expect(billGroupOf(s("a", "2026-12-14"), today)).toBe("week");
    expect(billGroupOf(s("a", "2026-12-21"), today)).toBe("week");
    expect(billGroupOf(s("a", "2026-12-22"), today)).toBe("month");
    expect(billGroupOf(s("a", "2027-01-02"), today)).toBe("later");
    expect(billGroupOf(s("a", null), today)).toBe("ended");
    expect(billGroupOf(s("a", "2026-12-15", { paused: true }), today)).toBe("paused");
  });
});

describe("groupBills", () => {
  it("orders groups, sorts by date, and totals expenses only", () => {
    const groups = groupBills([s("late", "2027-02-01"), s("b", "2026-12-20"), s("a", "2026-12-15"), s("pay", "2026-12-16", { type: "income", amount: 5000 })], today);
    expect(groups.map((g) => g.id)).toEqual(["week", "later"]);
    expect(groups[0]?.items.map((x) => x.id)).toEqual(["a", "pay", "b"]);
    expect(groups[0]?.total).toBe(2000);
  });
  it("leaves out empty groups", () => {
    expect(groupBills([], today)).toEqual([]);
  });
});

describe("monthlyAmount", () => {
  it("turns each repeat into a month", () => {
    expect(monthlyAmount({ amount: 1000, every: 1, unit: "month" })).toBe(1000);
    expect(monthlyAmount({ amount: 1200, every: 3, unit: "month" })).toBe(400);
    expect(monthlyAmount({ amount: 12000, every: 1, unit: "year" })).toBe(1000);
    expect(monthlyAmount({ amount: 700, every: 1, unit: "week" })).toBe(3044);
  });
});

describe("monthlyTotals", () => {
  it("adds spends and income that still repeat, skipping paused, ended and transfers", () => {
    const groups = groupBills(
      [
        s("a", "2026-12-15", { every: 1, unit: "month" }),
        s("pay", "2027-01-02", { type: "income", amount: 5000, every: 1, unit: "month" }),
        s("p", "2026-12-16", { paused: true, every: 1, unit: "month" }),
        s("e", null, { every: 1, unit: "month" }),
        s("t", "2026-12-20", { type: "transfer", every: 1, unit: "month" }),
      ],
      today,
    );
    expect(monthlyTotals(groups)).toEqual({ spends: 1000, income: 5000 });
  });
});
