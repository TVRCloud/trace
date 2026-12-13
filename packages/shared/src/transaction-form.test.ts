import { describe, expect, it } from "vitest";
import { localDate } from "./accounts";
import type { Transaction } from "./transactions";
import { emptyTransactionForm, occurredAtFor, toCreateTransaction, toUpdateTransaction, transactionFormFrom } from "./transaction-form";

const A = "0195f3a0-0000-7000-8000-00000000000a";
const B = "0195f3a0-0000-7000-8000-00000000000b";
const C = "0195f3a0-0000-7000-8000-00000000000c";
const ID = "0195f3a0-0000-7000-8000-000000000001";

const tx: Transaction = {
  id: ID, type: "expense", amount: 25_050, accountId: A, toAccountId: null, categoryId: C, occurredAt: 1_700_000_000_000,
  localDate: "2023-11-14", payee: "Cafe", note: null, source: "manual", reviewStatus: null, createdAt: 1, updatedAt: 1,
};

describe("toCreateTransaction", () => {
  it("turns typed rupees into paise", () => {
    const values = { ...emptyTransactionForm(A, "2026-11-28"), amount: "250.5", categoryId: C, payee: " Cafe " };
    const result = toCreateTransaction(values, ID);
    expect(result.ok && result.input).toMatchObject({ amount: 25_050, payee: "Cafe", localDate: "2026-11-28", toAccountId: null });
  });

  it("puts problems on their fields", () => {
    const result = toCreateTransaction({ ...emptyTransactionForm(A), amount: "" }, ID);
    expect(result.ok ? null : result.errors).toMatchObject({ amount: "Enter an amount like 250 or 250.50.", categoryId: "Pick a category." });
    expect(toCreateTransaction(emptyTransactionForm(""), ID)).toEqual({ ok: false, errors: { accountId: "Pick an account." } });
  });

  it("needs two accounts for a transfer", () => {
    const result = toCreateTransaction({ ...emptyTransactionForm(A), type: "transfer", amount: "10", toAccountId: A }, ID);
    expect(result.ok ? null : result.errors).toEqual({ toAccountId: "Pick a different account to move money to." });
  });
});

describe("toUpdateTransaction", () => {
  it("sends nothing when nothing changed, keeping the original moment", () => {
    expect(toUpdateTransaction(transactionFormFrom(tx), tx)).toEqual({ ok: true, input: null });
  });

  it("sends only changed fields and clears the category for a transfer", () => {
    const values = { ...transactionFormFrom(tx), type: "transfer" as const, toAccountId: B };
    const result = toUpdateTransaction(values, tx);
    expect(result.ok && result.input).toEqual({ type: "transfer", toAccountId: B, categoryId: null });
  });
});

describe("occurredAtFor", () => {
  it("uses now for today and keeps the time of day for other days", () => {
    const now = new Date(2026, 10, 28, 14, 30);
    expect(occurredAtFor("2026-11-28", now)).toBe(now.getTime());
    const other = new Date(occurredAtFor("2026-11-20", now));
    expect([other.getDate(), other.getHours(), other.getMinutes()]).toEqual([20, 14, 30]);
  });
});

describe("occurredAtFor with the settings-zone today", () => {
  // A device on one day while the settings zone is on the next (New York device, Kolkata settings), and the reverse.
  const now = new Date("2026-11-28T20:00:00Z");
  const device = localDate(now);
  const shift = (day: string, by: number) => {
    const [y, m, d] = day.split("-").map(Number);
    return localDate(new Date(y!, m! - 1, d! + by, 12));
  };

  it.each([
    ["settings day is ahead of the device", shift(device, 1)],
    ["settings day is behind the device", shift(device, -1)],
  ])("%s: today's entry gets the real instant and its date is the settings today", (_, settingsToday) => {
    expect(occurredAtFor(settingsToday, now, undefined, settingsToday)).toBe(now.getTime());
    const result = toCreateTransaction({ ...emptyTransactionForm(A, settingsToday), amount: "10", categoryId: C }, ID, settingsToday);
    expect(result.ok && result.input).toMatchObject({ localDate: settingsToday });
  });

  it("the device's own day is another day when the settings today differs", () => {
    const settingsToday = shift(device, 1);
    const at = new Date(occurredAtFor(device, now, undefined, settingsToday));
    expect(localDate(at)).toBe(device);
    expect([at.getHours(), at.getMinutes()]).toEqual([now.getHours(), now.getMinutes()]);
  });
});
