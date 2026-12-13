import { describe, expect, it } from "vitest";
import { billsDueSoon, dueAt, dueState, firstIndexOnOrAfter, isCalendarDate, occurrenceDate, repeatLabel } from "./recurring";
import { createRecurringSchema } from "./recurring-schemas";

const monthly31 = { startDate: "2026-01-31", every: 1, unit: "month" as const };

describe("occurrenceDate", () => {
  it("counts days and weeks from the start", () => {
    expect(occurrenceDate({ startDate: "2026-12-09", every: 3, unit: "day" }, 2)).toBe("2026-12-15");
    expect(occurrenceDate({ startDate: "2026-12-09", every: 2, unit: "week" }, 1)).toBe("2026-12-23");
  });
  it("keeps the start day of the month and clamps in shorter months", () => {
    expect(occurrenceDate(monthly31, 0)).toBe("2026-01-31");
    expect(occurrenceDate(monthly31, 1)).toBe("2026-02-28");
    expect(occurrenceDate(monthly31, 2)).toBe("2026-03-31");
    expect(occurrenceDate(monthly31, 13)).toBe("2027-02-28");
  });
  it("counts years from the start, a leap day lands on 28 Feb in other years", () => {
    const leap = { startDate: "2028-02-29", every: 1, unit: "year" as const };
    expect(occurrenceDate(leap, 1)).toBe("2029-02-28");
    expect(occurrenceDate(leap, 4)).toBe("2032-02-29");
  });
  it("crosses year ends", () => {
    expect(occurrenceDate({ startDate: "2026-11-15", every: 2, unit: "month" }, 1)).toBe("2027-01-15");
  });
});

describe("firstIndexOnOrAfter", () => {
  it("is 0 for today or an earlier date", () => {
    expect(firstIndexOnOrAfter(monthly31, "2026-01-01")).toBe(0);
    expect(firstIndexOnOrAfter(monthly31, "2026-01-31")).toBe(0);
  });
  it("finds the exact occurrence, on it or just after", () => {
    expect(firstIndexOnOrAfter(monthly31, "2026-02-28")).toBe(1);
    expect(firstIndexOnOrAfter(monthly31, "2026-03-01")).toBe(2);
    expect(firstIndexOnOrAfter({ startDate: "2026-12-01", every: 10, unit: "day" }, "2026-12-12")).toBe(2);
    expect(firstIndexOnOrAfter({ startDate: "2020-05-10", every: 1, unit: "year" }, "2026-12-09")).toBe(7);
  });
  it("agrees with occurrenceDate for many starts and dates", () => {
    for (const unit of ["day", "week", "month", "year"] as const) {
      for (const startDate of ["2024-01-31", "2024-02-29", "2026-12-09"]) {
        const rule = { startDate, every: 2, unit };
        for (const date of ["2026-12-09", "2027-03-01", "2030-02-28", "2024-01-30"]) {
          const k = firstIndexOnOrAfter(rule, date);
          expect(occurrenceDate(rule, k) >= date).toBe(true);
          if (k > 0) expect(occurrenceDate(rule, k - 1) < date).toBe(true);
        }
      }
    }
  });
});

describe("dueAt and dueState", () => {
  it("is null after the end date", () => {
    expect(dueAt(monthly31, "2026-03-15", 2)).toBeNull();
    expect(dueAt(monthly31, "2026-03-31", 2)).toBe("2026-03-31");
  });
  it("reads where a series stands", () => {
    expect(dueState({ nextDue: null, paused: false }, "2026-12-09")).toBe("ended");
    expect(dueState({ nextDue: "2026-12-01", paused: true }, "2026-12-09")).toBe("paused");
    expect(dueState({ nextDue: "2026-12-09", paused: false }, "2026-12-09")).toBe("due");
    expect(dueState({ nextDue: "2026-12-10", paused: false }, "2026-12-09")).toBe("upcoming");
  });
  it("labels the repeat", () => {
    expect(repeatLabel(1, "month")).toBe("Every month");
    expect(repeatLabel(2, "week")).toBe("Every 2 weeks");
  });
});

describe("createRecurringSchema", () => {
  const base = { id: "0198f3a2-7b1c-7d4e-8f5a-1234567890ab", type: "expense", amount: 1500000, accountId: "0198f3a2-7b1c-7d4e-8f5a-1234567890ac", categoryId: "0198f3a2-7b1c-7d4e-8f5a-1234567890ad", unit: "month", startDate: "2026-12-01" };
  it("fills defaults: every 1, no end, auto-post off", () => {
    const parsed = createRecurringSchema.parse(base);
    expect(parsed).toMatchObject({ every: 1, endDate: null, autoPost: false, toAccountId: null, payee: null });
  });
  it("needs a category for spending and two accounts for a transfer", () => {
    expect(createRecurringSchema.safeParse({ ...base, categoryId: null }).success).toBe(false);
    expect(createRecurringSchema.safeParse({ ...base, type: "transfer", categoryId: null, toAccountId: null }).success).toBe(false);
  });
  it("rejects an end date before the start", () => {
    const r = createRecurringSchema.safeParse({ ...base, endDate: "2026-11-30" });
    expect(r.success).toBe(false);
  });
});

describe("calendar dates", () => {
  it("accepts real days from 1900 and rejects the rest", () => {
    expect(isCalendarDate("2026-12-09")).toBe(true);
    expect(isCalendarDate("2028-02-29")).toBe(true);
    expect(isCalendarDate("2026-02-30")).toBe(false);
    expect(isCalendarDate("1899-12-31")).toBe(false);
    expect(isCalendarDate("2026-13-01")).toBe(false);
    expect(isCalendarDate("+010000-01-01")).toBe(false);
  });
  it("ends the series instead of passing year 9999", () => {
    expect(dueAt({ startDate: "9999-12-31", every: 1, unit: "day" }, null, 1)).toBeNull();
    expect(dueAt({ startDate: "9999-06-15", every: 1, unit: "year" }, null, 1)).toBeNull();
  });
  it("rejects a start date that is not a real day", () => {
    const base = { id: "0198f3a2-7b1c-7d4e-8f5a-1234567890ab", type: "expense", amount: 100, accountId: "0198f3a2-7b1c-7d4e-8f5a-1234567890ac", categoryId: "0198f3a2-7b1c-7d4e-8f5a-1234567890ad", unit: "month" };
    expect(createRecurringSchema.safeParse({ ...base, startDate: "2026-02-30" }).success).toBe(false);
    expect(createRecurringSchema.safeParse({ ...base, startDate: "9999-12-31" }).success).toBe(true);
  });
});

describe("billsDueSoon", () => {
  const s = (nextDue: string | null, paused = false) => ({ nextDue, paused });
  it("counts overdue, today and the next 3 days; not later, paused or ended ones", () => {
    const list = [s("2026-12-10"), s("2026-12-13"), s("2026-12-16"), s("2026-12-17"), s("2026-12-14", true), s(null)];
    expect(billsDueSoon(list, "2026-12-13")).toBe(3);
  });
  it("stops counting at the limit", () => {
    expect(billsDueSoon(Array.from({ length: 30 }, () => s("2026-12-13")), "2026-12-13")).toBe(20);
  });
});
