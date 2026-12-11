import type { D1Database } from "@cloudflare/workers-types";
import { type CaptureParsed, type RereadItem, SYNC_BATCH_MAX } from "@trace/shared/captures";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { meter, raceBeforeWrite, startD1 } from "../../lib/d1-test-harness";
import { WRITE_LIMITS } from "../../lib/rate-limit";
import { rereadCaptures } from "./captures.service";

// Re-reading captures that wait in Review (ADR 0027 amendment) against a real local D1: the migrations as
// shipped, the balance triggers included.

vi.mock("../../lib/session", async (original) => {
  const real = await original<typeof import("../../lib/session")>();
  // Signed in as whoever the x-user header says; the real session check is covered elsewhere.
  const requireAuth: typeof real.requireAuth = () => async (c, next) => {
    c.set("user", { id: c.req.header("x-user") } as never);
    await next();
  };
  return { ...real, requireAuth };
});

const { reviewRoutes } = await import("../review/review.routes");

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const OTHER = "u2";
const BANK = "0195f3a0-0000-7000-8000-00000000000a";
const OTHER_BANK = "0195f3a0-0000-7000-8000-00000000000b";
const FOOD = "0195f3a0-0000-7000-8000-0000000000f0";

let n = 0;
/** A capture as an old parser stored it: by default pending, no amount, version 6. */
async function capture(over: { user?: string; status?: string; amount?: number | null; type?: string | null; confidence?: number; version?: number; last4?: string | null; merchant?: string | null } = {}) {
  n += 1;
  const id = `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
  const amount = "amount" in over ? over.amount : null;
  await DB.prepare(
    `insert into captures (id, user_id, channel, sender, content_hash, received_at, local_date, parser_id, parser_version, confidence,
       type, amount, currency, last4, merchant, reason, status, created_at, updated_at)
     values (?, ?, 'sms', 'HDFCBK', ?, 1795900000000, '2026-12-01', 'generic', ?, ?, ?, ?, 'INR', ?, ?, ?, ?, 1, 1)`,
  )
    .bind(
      id,
      over.user ?? U,
      n.toString(16).padStart(64, "0"),
      over.version ?? 6,
      over.confidence ?? 0.2,
      over.type ?? null,
      amount ?? null,
      "last4" in over ? (over.last4 ?? null) : "1234",
      over.merchant ?? null,
      amount ? "low_confidence" : "not_money",
      over.status ?? "pending",
    )
    .run();
  return id;
}

const parse = (over: Partial<CaptureParsed> = {}): CaptureParsed => ({
  kind: "money", parserId: "hdfc-card", parserVersion: 7, confidence: 0.9, type: "expense", amount: 4000, currency: "INR", last4: "1234",
  instrument: "card", merchant: "SHOP", ref: null, bankName: "HDFC Bank", occurredAt: 1795899000000, atm: false, cardPayment: false, balance: null,
  ...over,
});
const item = (captureId: string, over: Partial<CaptureParsed> = {}, parserVersion = 7): RereadItem => ({ captureId, parserVersion, parse: parse(over) });

type Row = { status: string; last4: string | null; amount: number | null; type: string | null; confidence: number; parser_version: number; parser_id: string; reason: string | null; transaction_id: string | null; account_id: string | null; merchant: string | null };
const row = async (id: string) => (await DB.prepare("select * from captures where id = ?").bind(id).first<Row>())!;
const txFor = async (id: string) => (await DB.prepare("select * from transactions where capture_id = ?").bind(id).all<{ id: string; amount: number; type: string; account_id: string; category_id: string; local_date: string; occurred_at: number; source: string; review_status: string }>()).results;
const balance = async (accountId: string) => await DB.prepare("select delta, n from account_balances where account_id = ?").bind(accountId).first<{ delta: number; n: number }>();

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user (id, name, email) values (?, 'u2', 'u2@example.com')").bind(OTHER),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Card', 'credit_card', ?, ?)").bind(BANK, U, now, now),
    DB.prepare("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, 'Theirs', 'bank', ?, ?)").bind(OTHER_BANK, OTHER, now, now),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '1234')").bind(BANK, U),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '1234')").bind(OTHER_BANK, OTHER),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Other', ?, ?)").bind(FOOD, U, now, now),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("rereadCaptures", () => {
  it("a better read makes the transaction, resolves the capture and moves the balance", async () => {
    const id = await capture();
    const before = (await balance(BANK)) ?? { delta: 0, n: 0 };
    const m = meter(DB);
    const [result] = await rereadCaptures(m.DB, U, [item(id)]);
    expect(m.queries).toBe(2);
    expect(result).toMatchObject({ captureId: id, outcome: "created", reason: null });
    const [tx] = await txFor(id);
    expect(tx).toMatchObject({ id: result!.transactionId, amount: 4000, type: "expense", account_id: BANK, category_id: FOOD, local_date: "2026-12-01", occurred_at: 1795899000000, source: "sms", review_status: "unreviewed" });
    expect(await row(id)).toMatchObject({ status: "resolved", transaction_id: tx!.id, amount: 4000, type: "expense", parser_version: 7, parser_id: "hdfc-card", confidence: 0.9, reason: null, account_id: BANK, merchant: "SHOP" });
    expect(await balance(BANK)).toEqual({ delta: before.delta - 4000, n: before.n + 1 });
  });

  it("a better read with no matching account stays queued, amount filled, reason no_matching_account", async () => {
    const id = await capture({ last4: "9999" });
    const [result] = await rereadCaptures(DB, U, [item(id, { last4: "9999" })]);
    expect(result).toEqual({ captureId: id, outcome: "queued", reason: "no_matching_account", transactionId: null });
    expect(await row(id)).toMatchObject({ status: "pending", amount: 4000, type: "expense", parser_version: 7, reason: "no_matching_account", transaction_id: null, account_id: null });
    expect(await txFor(id)).toEqual([]);
  });

  it("a better read that misses a field keeps the stored one and still matches the account", async () => {
    await DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '5150')").bind(BANK, U).run();
    const id = await capture({ amount: 4000, type: "expense", confidence: 0.6, last4: "5150", merchant: "OLD SHOP" });
    const [result] = await rereadCaptures(DB, U, [item(id, { last4: null, merchant: null, bankName: null, confidence: 0.9 })]);
    expect(result).toMatchObject({ captureId: id, outcome: "created" });
    expect(await row(id)).toMatchObject({ status: "resolved", last4: "5150", merchant: "OLD SHOP", account_id: BANK, confidence: 0.9, parser_version: 7 });
    expect((await txFor(id))[0]).toMatchObject({ account_id: BANK, amount: 4000 });
  });

  it("skips a worse or equal read and changes nothing", async () => {
    const id = await capture({ amount: 4000, type: "expense", confidence: 0.6 });
    const before = await row(id);
    const results = await rereadCaptures(DB, U, [item(id, { confidence: 0.6 })]);
    expect(results).toEqual([{ captureId: id, outcome: "skipped", reason: null, transactionId: null }]);
    await rereadCaptures(DB, U, [item(id, { confidence: 0.5 })]);
    await rereadCaptures(DB, U, [item(id, { kind: "unknown", amount: null, type: null, confidence: 0.9 })]);
    expect(await row(id)).toEqual(before);
  });

  it("skips a read from the same or an older parser version", async () => {
    const id = await capture({ version: 7 });
    const before = await row(id);
    const results = await rereadCaptures(DB, U, [item(id, {}, 7)]);
    expect(results[0]!.outcome).toBe("skipped");
    const older = await capture({ version: 7 });
    expect((await rereadCaptures(DB, U, [item(older, {}, 6)]))[0]!.outcome).toBe("skipped");
    expect(await row(id)).toEqual(before);
    expect(await txFor(id)).toEqual([]);
  });

  it("skips resolved and discarded captures", async () => {
    const resolved = await capture({ status: "resolved" });
    const discarded = await capture({ status: "discarded" });
    const results = await rereadCaptures(DB, U, [item(resolved), item(discarded)]);
    expect(results.map((r) => r.outcome)).toEqual(["skipped", "skipped"]);
    expect((await row(discarded)).status).toBe("discarded");
    expect(await txFor(resolved)).toEqual([]);
    expect(await txFor(discarded)).toEqual([]);
  });

  it("skips another person's capture and a missing one alike, and leaves theirs unchanged", async () => {
    const theirs = await capture({ user: OTHER });
    const before = await row(theirs);
    const missing = "0195f3a0-0000-7000-8000-ffffffffffff";
    const results = await rereadCaptures(DB, U, [item(theirs), item(missing)]);
    expect(results).toEqual([
      { captureId: theirs, outcome: "skipped", reason: null, transactionId: null },
      { captureId: missing, outcome: "skipped", reason: null, transactionId: null },
    ]);
    expect(await row(theirs)).toEqual(before);
    expect(await txFor(theirs)).toEqual([]);
  });

  it("answers each item in order, mixing outcomes in one batch", async () => {
    const make = await capture();
    const wait = await capture({ last4: "5555" });
    const keep = await capture({ status: "discarded" });
    const results = await rereadCaptures(DB, U, [item(wait, { last4: "5555" }), item(keep), item(make)]);
    expect(results.map((r) => [r.captureId, r.outcome])).toEqual([[wait, "queued"], [keep, "skipped"], [make, "created"]]);
  });

  it("re-reads a full batch in one read and one write query", async () => {
    const ids: string[] = [];
    for (let i = 0; i < SYNC_BATCH_MAX; i++) ids.push(await capture({ last4: i % 2 ? "1234" : "3333" }));
    const m = meter(DB);
    const results = await rereadCaptures(m.DB, U, ids.map((id, i) => item(id, { last4: i % 2 ? "1234" : "3333" })));
    expect(m.queries).toBe(2);
    expect(results.filter((r) => r.outcome === "created")).toHaveLength(SYNC_BATCH_MAX / 2);
    expect(results.filter((r) => r.outcome === "queued")).toHaveLength(SYNC_BATCH_MAX / 2);
  });

  it("a capture resolved between the read and the write is skipped and no transaction is made", async () => {
    const id = await capture();
    const other = await capture({ last4: "7777" });
    const before = await balance(BANK);
    const racing = raceBeforeWrite(DB, () => DB.prepare("update captures set status = 'resolved' where id = ?").bind(id).run());
    const results = await rereadCaptures(racing, U, [item(id), item(other, { last4: "7777" })]);
    expect(results[0]).toEqual({ captureId: id, outcome: "skipped", reason: null, transactionId: null });
    // The rest of the batch still applies on the second try.
    expect(results[1]).toMatchObject({ captureId: other, outcome: "queued", reason: "no_matching_account" });
    expect(await txFor(id)).toEqual([]);
    expect(await row(id)).toMatchObject({ amount: null, parser_version: 6 });
    expect(await balance(BANK)).toEqual(before);
  });

  it("a queued capture discarded between the read and the write is skipped", async () => {
    const id = await capture({ last4: "8888" });
    const racing = raceBeforeWrite(DB, () => DB.prepare("update captures set status = 'discarded' where id = ?").bind(id).run());
    const [result] = await rereadCaptures(racing, U, [item(id, { last4: "8888" })]);
    expect(result!.outcome).toBe("skipped");
    expect(await row(id)).toMatchObject({ status: "discarded", amount: null, parser_version: 6 });
  });
});

describe("POST /captures/reread", () => {
  const send = (body: unknown, user = U) =>
    reviewRoutes.request(
      "/captures/reread",
      { method: "POST", headers: { "content-type": "application/json", "x-user": user }, body: JSON.stringify(body) },
      { DB, BETTER_AUTH_URL: "http://localhost:5173" },
    );

  it("answers 200 with one result per item", async () => {
    const id = await capture({ last4: "4444" });
    const res = await send({ items: [item(id, { last4: "4444" })] });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ results: [{ captureId: id, outcome: "queued", reason: "no_matching_account", transactionId: null }] });
  });

  it("refuses repeated capture ids, an empty or too long list, and a bad version with 400 VALIDATION_ERROR", async () => {
    const id = await capture();
    const many = Array.from({ length: SYNC_BATCH_MAX + 1 }, (_, i) => item(`0195f3a0-0000-7000-8000-${String(900_000 + i).padStart(12, "0")}`));
    for (const body of [{ items: [item(id), item(id)] }, { items: [] }, { items: many }, { items: [{ ...item(id), parserVersion: 0 }] }]) {
      const res = await send(body);
      expect(res.status).toBe(400);
      expect(((await res.json()) as { code: string }).code).toBe("VALIDATION_ERROR");
    }
    expect((await row(id)).parser_version).toBe(6);
  });

  it("counts against the capture sync bucket: 429 with Retry-After once it is full", async () => {
    const user = "u-limit";
    await DB.prepare("insert into user (id, name, email) values (?, 'l', 'l@example.com')").bind(user).run();
    const key = `api:sync:${user}`;
    expect((await send({ items: [item(await capture())] }, user)).status).toBe(200);
    expect((await DB.prepare("select count from rate_limit where key = ?").bind(key).first<{ count: number }>())?.count).toBe(1);
    await DB.prepare("update rate_limit set count = ? where key = ?").bind(WRITE_LIMITS.sync.max, key).run();
    const refused = await send({ items: [item(await capture())] }, user);
    expect(refused.status).toBe(429);
    expect(((await refused.json()) as { code: string }).code).toBe("RATE_LIMITED");
    expect(Number(refused.headers.get("retry-after"))).toBeGreaterThanOrEqual(1);
  });
});
