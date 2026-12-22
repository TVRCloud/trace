import type { D1Database } from "@cloudflare/workers-types";
import type { CaptureItem, CaptureParsed, RereadItem } from "@trace/shared/captures";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { meter, startD1 } from "../../test/d1-harness";
import { rereadCaptures, syncCaptures } from "./captures.service";

// A re-read applies the same cross-channel twin rule as sync (ADR 0025 amendment), on a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const ACCOUNT = "0195f3a0-0000-7000-8000-00000000000a";
const CATEGORY = "0195f3a0-0000-7000-8000-0000000000f0";
const T0 = 1795900000000;

let n = 0;
let t = T0;
const uuid = () => `0195f3a0-0000-7000-8000-${String((n += 1)).padStart(12, "0")}`;
const hash = () => n.toString(16).padStart(64, "0");
const parse = (over: Partial<CaptureParsed> = {}): CaptureParsed => ({
  kind: "money", parserId: "hdfc", parserVersion: 7, confidence: 0.9, type: "expense", amount: 25000, currency: "INR", last4: "1234",
  instrument: "account", merchant: "SWIGGY", ref: null, bankName: "HDFC Bank", occurredAt: null, atm: false, cardPayment: false, balance: null,
  ...over,
});
const synced = (channel: "sms" | "notification", at: number, over: Partial<CaptureParsed> = {}): CaptureItem => ({
  id: uuid(), channel, sender: null, packageName: null, contentHash: hash(), receivedAt: at, localDate: "2026-12-01", parse: parse(over),
});
/** A sms capture an old parser left in Review with no amount (so any read with money is better). */
async function oldSms(at: number, merchant: string | null = null) {
  const id = uuid();
  await DB.prepare(
    `insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, last4, merchant, reason, status, created_at, updated_at)
     values (?, ?, 'sms', ?, ?, '2026-12-01', 'generic', 6, 0.2, '1234', ?, 'not_money', 'pending', 1, 1)`,
  ).bind(id, U, hash(), at, merchant).run();
  return id;
}
const reread = (captureId: string, over: Partial<CaptureParsed> = {}): RereadItem => ({ captureId, parserVersion: 7, parse: parse(over) });
const txCount = async () => (await DB.prepare("select count(*) n from transactions where user_id = ?").bind(U).first<{ n: number }>())!.n;
const row = async (id: string) => (await DB.prepare("select status, transaction_id, reason, amount from captures where id = ?").bind(id).first<{ status: string; transaction_id: string | null; reason: string | null; amount: number | null }>())!;
/** Each test gets its own hour so nothing from another test is a twin. */
const hour = () => (t += 3_600_000);

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Bank', 'bank', ?, ?)").bind(ACCOUNT, U, now, now),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '1234')").bind(ACCOUNT, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Other', ?, ?)").bind(CATEGORY, U, now, now),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("rereadCaptures: twins", () => {
  it("a re-read of the SMS copy of a payment already booked from the notification makes no second transaction", async () => {
    const at = hour();
    const [booked] = await syncCaptures(DB, U, [synced("notification", at + 60_000)]);
    expect(booked).toMatchObject({ outcome: "created" });
    const id = await oldSms(at, "SWIGGY");
    const before = await txCount();
    const m = meter(DB);
    const [result] = await rereadCaptures(m.DB, U, [reread(id)]);
    expect(m.queries).toBe(2);
    expect(result).toEqual({ captureId: id, outcome: "duplicate", reason: null, transactionId: booked!.transactionId });
    expect(await txCount()).toBe(before);
    expect(await row(id)).toEqual({ status: "discarded", transaction_id: booked!.transactionId, reason: null, amount: 25000 });
  });

  it("a twin still waiting in Review is discarded when the re-read is booked", async () => {
    const at = hour();
    // The notification waits in Review: its digits match no account.
    const [waiting] = await syncCaptures(DB, U, [synced("notification", at + 30_000, { last4: "9999" })]);
    expect(waiting).toMatchObject({ outcome: "queued" });
    const id = await oldSms(at, "SWIGGY");
    const before = await txCount();
    // 9999 on the twin and 1234 on the re-read: different digits are two payments, so first make them agree.
    await DB.prepare("update captures set last4 = '1234' where id = ?").bind(waiting!.id).run();
    const [result] = await rereadCaptures(DB, U, [reread(id)]);
    expect(result).toMatchObject({ captureId: id, outcome: "created" });
    expect(await txCount()).toBe(before + 1);
    expect(await row(waiting!.id)).toMatchObject({ status: "discarded", transaction_id: result!.transactionId, reason: null });
    expect(await row(id)).toMatchObject({ status: "resolved", transaction_id: result!.transactionId });
  });

  it("not a twin: another amount or too far apart books as before", async () => {
    const at = hour();
    await syncCaptures(DB, U, [synced("notification", at + 60_000, { amount: 111 })]);
    await syncCaptures(DB, U, [synced("notification", at + 20 * 60_000)]);
    const id = await oldSms(at, "SWIGGY");
    const before = await txCount();
    const [result] = await rereadCaptures(DB, U, [reread(id)]);
    expect(result).toMatchObject({ outcome: "created" });
    expect(await txCount()).toBe(before + 1);
  });

  it("a missing merchant never matches", async () => {
    const at = hour();
    await syncCaptures(DB, U, [synced("notification", at + 60_000, { merchant: null })]);
    const id = await oldSms(at);
    const before = await txCount();
    const [result] = await rereadCaptures(DB, U, [reread(id, { merchant: null })]);
    expect(result).toMatchObject({ outcome: "created" });
    expect(await txCount()).toBe(before + 1);
  });

  it("an equal reference joins them even with no merchant", async () => {
    const at = hour();
    const [booked] = await syncCaptures(DB, U, [synced("notification", at + 60_000, { merchant: null, ref: "R7" })]);
    const id = await oldSms(at);
    const before = await txCount();
    const [result] = await rereadCaptures(DB, U, [reread(id, { merchant: null, ref: "R7" })]);
    expect(result).toEqual({ captureId: id, outcome: "duplicate", reason: null, transactionId: booked!.transactionId });
    expect(await txCount()).toBe(before);
  });
});

describe("rereadCaptures: twins inside one batch", () => {
  it("a later item that is the twin of an earlier booked one stays duplicate, one transaction", async () => {
    const at = hour();
    // The notification waits in Review (later in the batch); the SMS is booked first and discards it.
    const [waiting] = await syncCaptures(DB, U, [synced("notification", at + 30_000, { last4: "9999" })]);
    await DB.prepare("update captures set last4 = '1234', amount = null, type = null, merchant = null, parser_version = 6, confidence = 0.2, reason = 'not_money' where id = ?").bind(waiting!.id).run();
    const sms = await oldSms(at, "SWIGGY");
    const before = await txCount();
    const results = await rereadCaptures(DB, U, [reread(sms), reread(waiting!.id)]);
    expect(results[0]).toMatchObject({ captureId: sms, outcome: "created" });
    expect(results[1]).toEqual({ captureId: waiting!.id, outcome: "duplicate", reason: null, transactionId: results[0]!.transactionId });
    expect(await txCount()).toBe(before + 1);
    expect(await row(waiting!.id)).toMatchObject({ status: "discarded", transaction_id: results[0]!.transactionId });
  });

  it("created then a later item matching the old entry: duplicate of the booked one, not a second booking", async () => {
    const at = hour();
    const [booked] = await syncCaptures(DB, U, [synced("notification", at + 60_000)]);
    const smsA = await oldSms(at, "SWIGGY");
    const smsB = await oldSms(at + 5_000, "SWIGGY");
    const before = await txCount();
    const results = await rereadCaptures(DB, U, [reread(smsA), reread(smsB)]);
    expect(results.map((r) => r.outcome)).toEqual(["duplicate", "duplicate"]);
    expect(results.map((r) => r.transactionId)).toEqual([booked!.transactionId, booked!.transactionId]);
    expect(await txCount()).toBe(before);
  });
});
