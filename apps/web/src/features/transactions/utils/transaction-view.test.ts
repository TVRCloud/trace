import { describe, expect, it } from "vitest";
import { ACCOUNT_LABEL, DIRECTION, WAITING_TEXT, accountLine, rowCells, rowCellsDense, rowMeta, sourceRow, spokenFigure, categoryMonthText, dayIn, momentText, duplicatePreset, shortReference, sourceText, timeOfDay, wasEdited, whenText } from "./transaction-view";

// 2026-12-12 09:02 UTC = 2:32 pm in Kolkata (UTC+5:30).
const AT = Date.UTC(2026, 11, 12, 9, 2);

describe("spokenFigure and labels", () => {
  it("names every direction in words", () => {
    expect(DIRECTION).toEqual({ expense: "Spent", income: "Received", transfer: "Moved" });
  });

  it("says the direction before the amount, without relying on the sign", () => {
    expect(spokenFigure({ type: "expense", amount: 34_900 })).toBe("Spent ₹349.00");
    expect(spokenFigure({ type: "income", amount: 5_000_000 })).toBe("Received ₹50,000.00");
    expect(spokenFigure({ type: "transfer", amount: 200_000 })).toBe("Moved ₹2,000.00");
  });
  it("labels the account row by direction", () => {
    expect(ACCOUNT_LABEL).toEqual({ expense: "Paid with", income: "Received in", transfer: "From" });
    expect(WAITING_TEXT).toBe("Waiting for review");
  });
});

describe("timeOfDay and whenText", () => {
  it("reads the time in the person's time zone", () => {
    expect(timeOfDay(AT, "Asia/Kolkata")).toBe("2:32 pm");
    expect(timeOfDay(AT, "UTC")).toBe("9:02 am");
  });
  it("falls back to the device's zone for an unknown zone instead of failing", () => {
    expect(timeOfDay(AT, "Not/AZone")).toMatch(/^\d{1,2}:\d{2} (am|pm)$/);
  });
  it("puts the day first: Today, Yesterday, or the date", () => {
    expect(whenText({ localDate: "2026-12-12", occurredAt: AT }, "2026-12-12", "Asia/Kolkata")).toBe("Today, 2:32 pm");
    expect(whenText({ localDate: "2026-12-12", occurredAt: AT }, "2026-12-13", "Asia/Kolkata")).toBe("Yesterday, 2:32 pm");
    expect(whenText({ localDate: "2026-11-28", occurredAt: AT }, "2026-12-13", "Asia/Kolkata")).toBe("28 Nov, 2:32 pm");
    expect(whenText({ localDate: "2025-11-28", occurredAt: AT }, "2026-12-13", "Asia/Kolkata")).toBe("28 Nov 2025, 2:32 pm");
  });
});

describe("dayIn and momentText", () => {
  it("finds the day in the person's zone, which can differ from UTC", () => {
    const lateUtc = Date.UTC(2026, 11, 12, 20, 0); // 1:30 am on the 13th in Kolkata
    expect(dayIn(lateUtc, "Asia/Kolkata")).toBe("2026-12-13");
    expect(dayIn(lateUtc, "UTC")).toBe("2026-12-12");
    expect(dayIn(lateUtc, "Not/AZone")).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });
  it("reads a moment day first", () => {
    expect(momentText(AT, "2026-12-12", "Asia/Kolkata")).toBe("Today, 2:32 pm");
  });
});

describe("sourceText", () => {
  it("names the capture channel and the bank", () => {
    expect(sourceText("sms", "HDFC")).toBe("Captured from SMS · HDFC");
    expect(sourceText("notification", null)).toBe("Captured from a bank notification");
  });
  it("says a manual entry was added by you", () => {
    expect(sourceText("manual", "HDFC")).toBe("Added by you");
  });
});

describe("sourceRow", () => {
  it("splits a captured row into its label and the channel with the bank", () => {
    expect(sourceRow("sms", "HDFC")).toEqual({ label: "Captured", value: "SMS · HDFC" });
    expect(sourceRow("notification", null)).toEqual({ label: "Captured", value: "Notification" });
  });
  it("says a manual entry was added by you", () => {
    expect(sourceRow("manual", "HDFC")).toEqual({ label: "Added", value: "Added by you" });
  });
});

describe("accountLine", () => {
  it("reads the bank and the last digits", () => {
    expect(accountLine({ name: "Salary" }, "HDFC", "2499")).toBe("HDFC •• 2499");
  });
  it("falls back to the name, with digits when it has them", () => {
    expect(accountLine({ name: "Wallet" })).toBe("Wallet");
    expect(accountLine({ name: "Visa" }, null, "1832")).toBe("Visa •• 1832");
  });
});

describe("categoryMonthText", () => {
  const overview = { today: "2026-12-13", byCategory: [{ categoryId: "food", spent: 421_050 }] };
  const t = { type: "expense" as const, categoryId: "food", localDate: "2026-12-02" };
  it("gives the category's month so far from the loaded Overview", () => {
    expect(categoryMonthText(overview, t, "Food")).toBe("₹4,211 on Food this month");
  });
  it("says nothing without the Overview, for another month, income, or no spending", () => {
    expect(categoryMonthText(undefined, t, "Food")).toBeNull();
    expect(categoryMonthText(overview, { ...t, localDate: "2026-11-30" }, "Food")).toBeNull();
    expect(categoryMonthText(overview, { ...t, type: "income" }, "Food")).toBeNull();
    expect(categoryMonthText(overview, { ...t, categoryId: "fuel" }, "Fuel")).toBeNull();
  });
});

describe("shortReference and wasEdited", () => {
  it("shows the id's last 8 characters", () => {
    expect(shortReference("019b1f2e-7c4a-7d21-9a3b-5e6f8c9d0a1b")).toBe("8c9d0a1b");
  });
  it("counts a change only after the first minute", () => {
    expect(wasEdited({ createdAt: 0, updatedAt: 30_000 })).toBe(false);
    expect(wasEdited({ createdAt: 0, updatedAt: 120_000 })).toBe(true);
  });
});

describe("duplicatePreset", () => {
  const live = { accountIds: new Set(["bank", "card"]), categoryIds: new Set(["food"]) };
  it("copies an expense's amount, account, category and payee", () => {
    expect(duplicatePreset({ type: "expense", amount: 25_000, accountId: "bank", toAccountId: null, categoryId: "food", payee: "Swiggy" }, live)).toEqual({
      type: "expense",
      amount: 25_000,
      accountId: "bank",
      toAccountId: undefined,
      categoryId: "food",
      payee: "Swiggy",
    });
  });
  it("copies both sides of a transfer and no category", () => {
    expect(duplicatePreset({ type: "transfer", amount: 100, accountId: "bank", toAccountId: "card", categoryId: null, payee: null }, live)).toMatchObject({
      accountId: "bank",
      toAccountId: "card",
      categoryId: undefined,
      payee: undefined,
    });
  });
  it("leaves out an archived account or category", () => {
    expect(duplicatePreset({ type: "expense", amount: 100, accountId: "old", toAccountId: null, categoryId: "gone", payee: null }, live)).toMatchObject({
      accountId: undefined,
      categoryId: undefined,
    });
  });
});

describe("rowMeta", () => {
  it("joins category, account and a captured source", () => {
    expect(rowMeta({ type: "expense", source: "sms", reviewStatus: "confirmed" }, { category: "Food", account: "HDFC" })).toBe("Food · HDFC · SMS");
  });
  it("says a captured payment waits for review", () => {
    expect(rowMeta({ type: "expense", source: "sms", reviewStatus: "unreviewed" }, { category: "Food", account: "HDFC" })).toBe("Food · HDFC · Waiting for review");
  });
  it("reads a transfer as from to to, and a manual entry has no source", () => {
    expect(rowMeta({ type: "transfer", source: "manual", reviewStatus: null }, { account: "A", toAccount: "B" })).toBe("A to B");
    expect(rowMeta({ type: "transfer", source: "manual", reviewStatus: null, payee: "Rent" }, { account: "A", toAccount: "B" })).toBe("Moved · A to B");
    expect(rowMeta({ type: "income", source: "manual", reviewStatus: null }, { category: "Salary", account: "A" })).toBe("Salary · A");
  });
});

describe("rowCells", () => {
  it("gives three columns: what, where and the source", () => {
    expect(rowCells({ type: "expense", source: "sms", reviewStatus: "confirmed", note: "Lunch" }, { category: "Food", account: "HDFC" })).toEqual(["Food", "HDFC", "SMS"]);
  });
  it("falls back to the note, then to an empty column", () => {
    expect(rowCells({ type: "income", source: "manual", reviewStatus: null, note: "March" }, { category: "Salary", account: "A" })).toEqual(["Salary", "A", "March"]);
    expect(rowCells({ type: "transfer", source: "manual", reviewStatus: null, note: null }, { account: "A", toAccount: "B" })).toEqual(["", "A to B", ""]);
  });
  it("shows a waiting edit before anything else", () => {
    expect(rowCells({ type: "expense", source: "sms", reviewStatus: "confirmed", note: null }, { category: "Food", account: "HDFC" }, true)[2]).toBe("Sending…");
  });
});

describe("rowCellsDense", () => {
  it("joins where and the last fact into the second column", () => {
    expect(rowCellsDense({ type: "expense", source: "sms", reviewStatus: "confirmed", note: "Lunch" }, { category: "Food", account: "HDFC" })).toEqual(["Food", "HDFC · SMS"]);
    expect(rowCellsDense({ type: "transfer", source: "manual", reviewStatus: null, note: null }, { account: "A", toAccount: "B" })).toEqual(["", "A to B"]);
  });
});
