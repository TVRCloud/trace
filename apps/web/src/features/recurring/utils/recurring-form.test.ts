import type { RecurringSeries } from "@trace/shared/recurring";
import { describe, expect, it } from "vitest";
import { emptyRecurringForm, recurringFormFrom, toCreateRecurring, toUpdateRecurring } from "./recurring-form";

const ID = "0190a0a0-0000-7000-8000-000000000001";
const ACC = "0190a0a0-0000-7000-8000-000000000002";
const CAT = "0190a0a0-0000-7000-8000-000000000003";
const series: RecurringSeries = {
  id: ID, type: "expense", amount: 19900, accountId: ACC, toAccountId: null, categoryId: CAT, payee: "Netflix", note: null,
  every: 1, unit: "month", startDate: "2026-01-05", endDate: null, nextDue: "2027-01-05", autoPost: false, paused: false, createdAt: 0, updatedAt: 0,
};

describe("recurring form", () => {
  it("creates from filled values", () => {
    const v = { ...emptyRecurringForm(ACC, "2026-12-09"), amount: "199", categoryId: CAT, payee: " Netflix " };
    const r = toCreateRecurring(v, ID);
    expect(r.ok).toBe(true);
    if (r.ok) expect(r.input).toMatchObject({ id: ID, amount: 19900, payee: "Netflix", every: 1, unit: "month", endDate: null, autoPost: false });
  });
  it("reports errors per field", () => {
    const r = toCreateRecurring({ ...emptyRecurringForm(ACC), categoryId: CAT, amount: "" }, ID);
    expect(r.ok === false && r.errors.amount).toBeTruthy();
    const noCat = toCreateRecurring({ ...emptyRecurringForm(ACC), amount: "5" }, ID);
    expect(noCat.ok === false && noCat.errors.categoryId).toBe("Pick a category.");
    const bad = toCreateRecurring({ ...emptyRecurringForm(ACC, "2026-12-09"), amount: "5", categoryId: CAT, endDate: "2026-01-01", every: "0" }, ID);
    expect(bad.ok === false && bad.errors.endDate).toBeTruthy();
    expect(bad.ok === false && bad.errors.every).toBeTruthy();
    expect(toCreateRecurring(emptyRecurringForm(""), ID)).toEqual({ ok: false, errors: { accountId: "Pick an account." } });
  });
  it("sends only changes on edit", () => {
    const v = recurringFormFrom(series);
    expect(toUpdateRecurring(v, series)).toEqual({ ok: true, input: null });
    expect(toUpdateRecurring({ ...v, amount: "250", autoPost: true }, series)).toEqual({ ok: true, input: { amount: 25000, autoPost: true } });
  });
});
