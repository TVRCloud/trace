import type { D1Database } from "@cloudflare/workers-types";
import type { CaptureItem, CaptureParsed } from "@trace/shared/captures";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { syncCaptures } from "./captures.service";

// The same payment arriving as an SMS and as a notification is kept once (ADR 0025 amendment), on a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const ACCOUNT = "0195f3a0-0000-7000-8000-00000000000a";
const OTHER = "0195f3a0-0000-7000-8000-0000000000f0";
const T0 = 1795900000000;

let n = 0;
const uuid = () => `0195f3a0-0000-7000-8000-${String((n += 1)).padStart(12, "0")}`;
const hash = () => n.toString(16).padStart(64, "0");
const parse = (over: Partial<CaptureParsed> = {}): CaptureParsed => ({
  kind: "money", parserId: "hdfc", parserVersion: 7, confidence: 0.9, type: "expense", amount: 25000, currency: "INR", last4: "1234",
  instrument: "account", merchant: "SWIGGY", ref: "R1", bankName: "HDFC Bank", occurredAt: null, atm: false, cardPayment: false, balance: null,
  ...over,
});
const item = (channel: "sms" | "notification", at: number, over: Partial<CaptureParsed> = {}): CaptureItem => {
  const id = uuid();
  return { id, channel, sender: null, packageName: null, contentHash: hash(), receivedAt: at, localDate: "2026-12-01", parse: parse(over) };
};
const txCount = async () => (await DB.prepare("select count(*) n from transactions where user_id = ?").bind(U).first<{ n: number }>())!.n;
const reviewCount = async () => (await DB.prepare("select count(*) n from captures where user_id = ? and status = 'pending'").bind(U).first<{ n: number }>())!.n;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', ?, ?)").bind(ACCOUNT, U, now, now),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '1234')").bind(ACCOUNT, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Other', ?, ?)").bind(OTHER, U, now, now),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("syncCaptures: one payment by SMS and by notification", () => {
  it("keeps the first and marks the second a duplicate, in the same sync or a later one", async () => {
    const sms = item("sms", T0);
    const [first] = await syncCaptures(DB, U, [sms]);
    expect(first).toMatchObject({ outcome: "created" });
    const note = item("notification", T0 + 90_000);
    const [second] = await syncCaptures(DB, U, [note]);
    expect(second).toEqual({ id: note.id, outcome: "duplicate", reason: null, transactionId: first!.transactionId });
    expect(await txCount()).toBe(1);
    // A retry of the duplicate answers the same.
    expect((await syncCaptures(DB, U, [{ ...note }]))[0]).toMatchObject({ outcome: "duplicate", transactionId: first!.transactionId });

    const later = item("sms", T0 + 3_600_000, { ref: "R9" });
    const pair = [later, item("notification", T0 + 3_600_000 + 5_000, { ref: "R9" })];
    const results = await syncCaptures(DB, U, pair);
    expect(results.map((r) => r.outcome)).toEqual(["created", "duplicate"]);
    expect(await txCount()).toBe(2);
  });

  it("keeps both when they are different payments", async () => {
    const base = T0 + 10_000_000;
    const out = await syncCaptures(DB, U, [
      item("sms", base, { amount: 100 }),
      item("notification", base + 1000, { amount: 200 }), // other amount
      item("notification", base + 2000, { amount: 100, ref: "OTHER" }), // other reference (first has R1)
      item("notification", base + 20 * 60_000, { amount: 100 }), // too late
      item("sms", base + 3000, { amount: 100, ref: "R1" }), // same channel as the first
    ]);
    expect(out.map((r) => r.outcome)).toEqual(["created", "created", "created", "created", "created"]);
  });

  it("a duplicate of a message still waiting in Review does not add a second Review item", async () => {
    const before = await reviewCount();
    const base = T0 + 30_000_000;
    const out = await syncCaptures(DB, U, [
      item("sms", base, { last4: "9999", amount: 777, ref: null }),
      item("notification", base + 2000, { last4: "9999", amount: 777, ref: null }),
    ]);
    expect(out.map((r) => r.outcome)).toEqual(["queued", "duplicate"]);
    expect(await reviewCount()).toBe(before + 1);
  });

  it("a missing merchant is not a wildcard, and two UPI payments to different merchants are both kept", async () => {
    const base = T0 + 50_000_000;
    const out = await syncCaptures(DB, U, [
      item("sms", base, { amount: 250, ref: null, merchant: null }),
      item("notification", base + 120_000, { amount: 250, ref: null, merchant: "Zomato" }),
      item("sms", base + 600_000, { amount: 100, ref: null, merchant: "ravi kumar" }),
      item("notification", base + 601_000, { amount: 100, ref: null, merchant: "asha stores" }),
      item("sms", base + 900_000, { amount: 300, ref: null, merchant: "Zomato" }),
      item("notification", base + 901_000, { amount: 300, ref: null, merchant: "zomato" }),
    ]);
    expect(out.map((r) => r.outcome)).toEqual(["created", "created", "created", "created", "created", "duplicate"]);
  });

  it("the better read wins: a waiting copy is discarded when the other channel's copy is booked", async () => {
    const base = T0 + 60_000_000;
    // The SMS has no known digits so it waits in Review; the notification knows the card and is booked.
    const sms = item("sms", base, { amount: 4242, last4: "1234", ref: "RB1", merchant: "Cafe", confidence: 0.5 });
    const [first] = await syncCaptures(DB, U, [sms]);
    expect(first!.outcome).toBe("queued");
    const note = item("notification", base + 30_000, { amount: 4242, last4: "1234", ref: "RB1", merchant: "Cafe" });
    const [second] = await syncCaptures(DB, U, [note]);
    expect(second).toMatchObject({ outcome: "created" });
    const earlier = await DB.prepare("select status, reason, transaction_id from captures where id = ?").bind(sms.id).first();
    expect(earlier).toEqual({ status: "discarded", reason: null, transaction_id: second!.transactionId });
    // A retry of the earlier one answers duplicate of the booked payment.
    expect((await syncCaptures(DB, U, [{ ...sms }]))[0]).toMatchObject({ outcome: "duplicate", transactionId: second!.transactionId });
  });
});
