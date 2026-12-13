import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { meter, raceBeforeWrite, startD1 } from "../../test/d1-harness";
import { getInbox, resolveCapture } from "./review.service";

// Resolving a message waiting in Review against a real local D1 (ADR 0025, ADR 0032): one guarded write batch, a card
// bill payment as a transfer to the card, and the suggested card in the inbox.

vi.mock("../../lib/session", async (original) => {
  const real = await original<typeof import("../../lib/session")>();
  // Signed in as whoever the x-user header says; the real session check is covered elsewhere.
  const requireAuth: typeof real.requireAuth = () => async (c, next) => {
    c.set("user", { id: c.req.header("x-user") } as never);
    await next();
  };
  return { ...real, requireAuth };
});

const { reviewRoutes } = await import("./review.routes");

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "u1";
const OTHER = "u2";
const uuid = (n: number) => `0195f3a0-0000-7000-8000-${String(n).padStart(12, "0")}`;
const BANK = uuid(900_001);
const CARD = uuid(900_002);
const CARD_B = uuid(900_003);
const ARCHIVED_CARD = uuid(900_004);
const OTHER_CARD = uuid(900_005);
const FOOD = uuid(900_006);
const SALARY = uuid(900_007);
const LINE = uuid(900_008);

let n = 0;
/** A capture waiting in Review: by default a card bill payment of ₹5,000 with the card's digits 4321. */
async function capture(over: { user?: string; status?: string; reason?: string; last4?: string | null } = {}) {
  n += 1;
  const id = uuid(n);
  await DB.prepare(
    `insert into captures (id, user_id, channel, sender, content_hash, received_at, local_date, parser_id, parser_version, confidence,
       type, amount, currency, last4, reason, status, created_at, updated_at)
     values (?, ?, 'sms', 'HDFCBK', ?, 1795900000000, '2026-12-01', 'hdfc', 7, 0.9, 'expense', 500000, 'INR', ?, ?, ?, 1, 1)`,
  )
    .bind(id, over.user ?? U, n.toString(16).padStart(64, "0"), "last4" in over ? over.last4 : "4321", over.reason ?? "card_payment", over.status ?? "pending")
    .run();
  return id;
}

let t = 0;
const txId = () => uuid(500_000 + (t += 1));
const transfer = (over: Record<string, unknown> = {}) => ({
  transactionId: txId(),
  accountId: BANK,
  toAccountId: CARD,
  categoryId: null,
  type: "transfer" as const,
  amount: 500000,
  payee: null,
  rememberDigits: false,
  ...over,
});
const expense = (over: Record<string, unknown> = {}) => ({
  transactionId: txId(),
  accountId: BANK,
  categoryId: FOOD,
  type: "expense" as const,
  amount: 25000,
  payee: "Shop",
  rememberDigits: false,
  ...over,
});

type CaptureRow = { status: string; transaction_id: string | null; account_id: string | null };
const row = async (id: string) => (await DB.prepare("select status, transaction_id, account_id from captures where id = ?").bind(id).first<CaptureRow>())!;
const txFor = async (id: string) =>
  (await DB.prepare("select * from transactions where capture_id = ?").bind(id).all<{ id: string; type: string; account_id: string; to_account_id: string | null; category_id: string | null; review_status: string; source: string }>()).results;
const balance = async (accountId: string) => (await DB.prepare("select delta, n from account_balances where account_id = ?").bind(accountId).first<{ delta: number; n: number }>()) ?? { delta: 0, n: 0 };

const send = (id: string, body: unknown, user = U) =>
  reviewRoutes.request(
    `/review/captures/${id}/resolve`,
    { method: "POST", headers: { "content-type": "application/json", "x-user": user }, body: JSON.stringify(body) },
    { DB, BETTER_AUTH_URL: "http://localhost:5173" },
  );

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const now = Date.now();
  const account = (id: string, user: string, name: string, type: string, archivedAt: number | null = null) =>
    DB.prepare("insert into accounts (id, user_id, name, type, archived_at, created_at, updated_at) values (?, ?, ?, ?, ?, ?, ?)").bind(id, user, name, type, archivedAt, now, now);
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 'u1', 'u1@example.com')").bind(U),
    DB.prepare("insert into user (id, name, email) values (?, 'u2', 'u2@example.com')").bind(OTHER),
    account(BANK, U, "Bank", "bank"),
    account(CARD, U, "Card", "credit_card"),
    account(CARD_B, U, "Other card", "credit_card"),
    account(ARCHIVED_CARD, U, "Old card", "credit_card", now),
    account(OTHER_CARD, OTHER, "Theirs", "credit_card"),
    DB.prepare("insert into credit_lines (id, user_id, created_at, updated_at) values (?, ?, ?, ?)").bind(LINE, U, now, now),
    // CARD is found by its card's last 4; CARD_B by saved digits; the archived card shares digits but is never suggested.
    DB.prepare("insert into account_cards (account_id, user_id, last_four, credit_line_id, updated_at) values (?, ?, '4321', ?, ?)").bind(CARD, U, LINE, now),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '7777')").bind(CARD_B, U),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '4321')").bind(ARCHIVED_CARD, U),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '8888')").bind(BANK, U),
    DB.prepare("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '8888')").bind(CARD_B, U),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', ?, ?)").bind(FOOD, U, now, now),
    DB.prepare("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'income', 'Salary', ?, ?)").bind(SALARY, U, now, now),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("resolve a card bill payment as a transfer", () => {
  it("makes a confirmed transfer from the bank to the card and resolves the capture in one write batch", async () => {
    const id = await capture();
    const [bank, card] = [await balance(BANK), await balance(CARD)];
    const m = meter(DB);
    const body = transfer({ rememberDigits: true });
    const result = await resolveCapture(m.DB, U, id, body);
    expect(result).toMatchObject({ ok: true, value: { id: body.transactionId, type: "transfer", accountId: BANK, toAccountId: CARD, categoryId: null, amount: 500000, source: "sms", reviewStatus: "confirmed", localDate: "2026-12-01" } });
    // capture read, refs check, card type check, hand-logged bill lookup, write batch
    expect(m.queries).toBe(5);
    expect(await row(id)).toEqual({ status: "resolved", transaction_id: body.transactionId, account_id: BANK });
    expect(await balance(BANK)).toEqual({ delta: bank.delta - 500000, n: bank.n + 1 });
    expect(await balance(CARD)).toEqual({ delta: card.delta + 500000, n: card.n + 1 });
    // The digits are remembered on the card the bill paid, not on the bank.
    const digits = await DB.prepare("select account_id from account_match_digits where digits = '4321' and user_id = ?").bind(U).all<{ account_id: string }>();
    expect(digits.results.map((d) => d.account_id).sort()).toEqual([ARCHIVED_CARD, CARD].sort());
  });

  it("answers 200 with the transfer over HTTP", async () => {
    const id = await capture();
    const body = transfer();
    const res = await send(id, body);
    expect(res.status).toBe(200);
    expect(await res.json()).toMatchObject({ id: body.transactionId, type: "transfer", toAccountId: CARD, categoryId: null });
  });

  it("refuses a transfer without a card, with a category, or to the same account: 400 with issue paths", async () => {
    const id = await capture();
    const issuesOf = async (body: unknown) => {
      const res = await send(id, body);
      expect(res.status).toBe(400);
      const json = (await res.json()) as { code: string; issues: { path: string }[] };
      expect(json.code).toBe("VALIDATION_ERROR");
      return json.issues.map((i) => i.path);
    };
    expect(await issuesOf(transfer({ toAccountId: null }))).toContain("toAccountId");
    expect(await issuesOf(transfer({ toAccountId: undefined }))).toContain("toAccountId");
    expect(await issuesOf(transfer({ categoryId: FOOD }))).toContain("categoryId");
    expect(await issuesOf(transfer({ toAccountId: BANK }))).toContain("toAccountId");
    expect(await issuesOf(expense({ categoryId: null }))).toContain("categoryId");
    expect(await issuesOf(expense({ toAccountId: CARD }))).toContain("toAccountId");
    expect(await issuesOf(expense({ amount: 1_000_000_000_001 }))).toContain("amount");
    expect((await row(id)).status).toBe("pending");
  });

  it("refuses a to-account that is not your live credit card: 400 on toAccountId, nothing written", async () => {
    const id = await capture();
    for (const to of [uuid(999_999), OTHER_CARD, ARCHIVED_CARD]) {
      const res = await send(id, transfer({ toAccountId: to }));
      expect(res.status).toBe(400);
      expect(((await res.json()) as { issues: { path: string }[] }).issues.map((i) => i.path)).toEqual(["toAccountId"]);
    }
    const cardToBank = await resolveCapture(DB, U, id, { ...transfer({ toAccountId: BANK }), accountId: CARD });
    expect(cardToBank).toEqual({
      ok: false,
      error: { kind: "INVALID", issues: [{ path: "accountId", message: "Pick the account the bill was paid from." }, { path: "toAccountId", message: "Pick the credit card this bill paid." }] },
    });
    expect(await txFor(id)).toEqual([]);
    expect((await row(id)).status).toBe("pending");
  });

  it("refuses paying a card from another card: 400 on accountId", async () => {
    const id = await capture();
    const res = await send(id, transfer({ accountId: CARD_B, toAccountId: CARD }));
    expect(res.status).toBe(400);
    expect(((await res.json()) as { issues: { path: string; message: string }[] }).issues).toEqual([{ path: "accountId", message: "Pick the account the bill was paid from." }]);
    expect(await txFor(id)).toEqual([]);
  });
});

describe("resolve: expense and income unchanged", () => {
  it("an expense still takes its category and confirms", async () => {
    const id = await capture({ reason: "no_matching_account", last4: "1111" });
    const body = expense({ rememberDigits: true });
    const result = await resolveCapture(DB, U, id, body);
    expect(result).toMatchObject({ ok: true, value: { type: "expense", categoryId: FOOD, toAccountId: null, payee: "Shop", reviewStatus: "confirmed" } });
    const saved = await DB.prepare("select account_id from account_match_digits where digits = '1111'").first<{ account_id: string }>();
    expect(saved?.account_id).toBe(BANK);
  });

  it("an income with an expense category is refused on categoryId", async () => {
    const id = await capture({ reason: "low_confidence" });
    const result = await resolveCapture(DB, U, id, expense({ type: "income" }));
    expect(result).toMatchObject({ ok: false, error: { kind: "INVALID", issues: [{ path: "categoryId" }] } });
    expect((await resolveCapture(DB, U, id, expense({ type: "income", categoryId: SALARY }))).ok).toBe(true);
  });
});

describe("resolve is atomic", () => {
  it("a double tap with the same transaction id makes one transaction and answers it both times", async () => {
    const id = await capture();
    const body = transfer();
    const [a, b] = await Promise.all([resolveCapture(DB, U, id, body), resolveCapture(DB, U, id, body)]);
    expect(a).toMatchObject({ ok: true, value: { id: body.transactionId } });
    expect(b).toMatchObject({ ok: true, value: { id: body.transactionId } });
    expect(await txFor(id)).toHaveLength(1);
    // A retry after it landed (the response was lost) is the same 200.
    const again = await send(id, body);
    expect(again.status).toBe(200);
    expect(await txFor(id)).toHaveLength(1);
  });

  it("two submits with different transaction ids make one transaction; the other is 404", async () => {
    const id = await capture();
    const results = await Promise.all([resolveCapture(DB, U, id, transfer()), resolveCapture(DB, U, id, transfer())]);
    expect(results.filter((r) => r.ok)).toHaveLength(1);
    expect(results.filter((r) => !r.ok)).toEqual([{ ok: false, error: "NOT_FOUND" }]);
    expect(await txFor(id)).toHaveLength(1);
  });

  it("a capture discarded between the read and the write gets no transaction: 404", async () => {
    const id = await capture();
    const bank = await balance(BANK);
    const raced = raceBeforeWrite(DB, () => DB.prepare("update captures set status = 'discarded' where id = ?").bind(id).run());
    const body = transfer({ rememberDigits: true, toAccountId: CARD_B });
    expect(await resolveCapture(raced, U, id, body)).toEqual({ ok: false, error: "NOT_FOUND" });
    expect(await DB.prepare("select id from transactions where id = ?").bind(body.transactionId).first()).toBeNull();
    expect(await balance(BANK)).toEqual(bank);
    expect((await row(id)).status).toBe("discarded");
  });

  it("a resolve racing another device's resolve with another id leaves only theirs", async () => {
    const id = await capture();
    const theirs = transfer();
    const raced = raceBeforeWrite(DB, () => resolveCapture(DB, U, id, theirs));
    expect(await resolveCapture(raced, U, id, transfer())).toEqual({ ok: false, error: "NOT_FOUND" });
    expect((await txFor(id)).map((x) => x.id)).toEqual([theirs.transactionId]);
  });

  it("a failed insert (id already used) rolls the capture back: 409, still waiting, no digits saved", async () => {
    const first = await capture();
    const used = transfer();
    expect((await resolveCapture(DB, U, first, used)).ok).toBe(true);
    const id = await capture({ last4: "2468" });
    const res = await send(id, transfer({ transactionId: used.transactionId, rememberDigits: true }));
    expect(res.status).toBe(409);
    expect(((await res.json()) as { code: string }).code).toBe("CONFLICT");
    expect(await row(id)).toEqual({ status: "pending", transaction_id: null, account_id: null });
    expect(await DB.prepare("select 1 from account_match_digits where digits = '2468'").first()).toBeNull();
  });

  it("another person's capture is 404", async () => {
    const id = await capture({ user: OTHER });
    expect((await send(id, transfer())).status).toBe(404);
    expect((await row(id)).status).toBe("pending");
  });
});

describe("inbox suggests the card a bill payment paid", () => {
  it("fills suggestedToAccountId for card payments only, and only when one live card matches", async () => {
    await DB.prepare("update captures set status = 'discarded' where user_id = ? and status = 'pending'").bind(U).run();
    const byLastFour = await capture({ last4: "4321" });
    const bySaved = await capture({ last4: "7777" });
    const tie = await capture({ last4: "8888" });
    const none = await capture({ last4: null });
    const notPayment = await capture({ last4: "4321", reason: "no_matching_account" });
    const inbox = await getInbox(DB, U);
    const suggested = Object.fromEntries(inbox.couldntMatch.map((c) => [c.id, c.suggestedToAccountId]));
    expect(suggested).toEqual({ [byLastFour]: CARD, [bySaved]: CARD_B, [tie]: CARD_B, [none]: null, [notPayment]: null });
  });
});

describe("a card bill already logged by hand", () => {
  const byHand = async (over: { date?: string; amount?: number; account?: string; to?: string; deleted?: boolean; captureId?: string | null } = {}) => {
    const id = uuid(700_000 + (t += 1));
    await DB.prepare(
      `insert into transactions (id, user_id, type, amount, account_id, to_account_id, occurred_at, local_date, source, review_status, deleted_at, capture_id, created_at, updated_at)
       values (?, ?, 'transfer', ?, ?, ?, 1795899000000, ?, 'manual', 'confirmed', ?, ?, 1000, 1000)`,
    )
      .bind(id, U, over.amount ?? 500000, over.account ?? BANK, over.to ?? CARD, over.date ?? "2026-12-02", over.deleted ? 5 : null, over.captureId ?? null)
      .run();
    return id;
  };
  const count = async () => (await DB.prepare("select count(*) n from transactions where user_id = ? and type = 'transfer' and deleted_at is null").bind(U).first<{ n: number }>())!.n;

  it("links the message to it instead of booking twice: balances unchanged, answer is the existing transfer", async () => {
    const hand = await byHand();
    const id = await capture();
    const [bank, card, transfers] = [await balance(BANK), await balance(CARD), await count()];
    const body = transfer();
    const result = await resolveCapture(DB, U, id, body);
    expect(result).toMatchObject({ ok: true, value: { id: hand, reviewStatus: "confirmed" } });
    expect(await row(id)).toEqual({ status: "resolved", transaction_id: hand, account_id: BANK });
    expect((await txFor(id)).map((x) => x.id)).toEqual([hand]);
    expect(await count()).toBe(transfers);
    expect(await balance(BANK)).toEqual(bank);
    expect(await balance(CARD)).toEqual(card);
    // The same resolve again, even with a new transactionId, is the same answer.
    expect(await resolveCapture(DB, U, id, transfer())).toMatchObject({ ok: true, value: { id: hand } });
    expect(await resolveCapture(DB, U, id, body)).toMatchObject({ ok: true, value: { id: hand } });
    // A different request for the same message (other amount, accounts or type) is a conflict showing the transfer.
    expect(await resolveCapture(DB, U, id, transfer({ amount: 100 }))).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { id: hand } } });
    expect(await resolveCapture(DB, U, id, transfer({ toAccountId: CARD_B }))).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { id: hand } } });
    expect(await resolveCapture(DB, U, id, expense())).toMatchObject({ ok: false, error: { kind: "CONFLICT", current: { id: hand } } });
  });

  it("books normally when nothing matches: other amount, accounts, date, deleted, or already linked to a message", async () => {
    await byHand({ amount: 123 });
    await byHand({ to: CARD_B });
    await byHand({ date: "2026-12-09" });
    await byHand({ deleted: true });
    await byHand({ captureId: await capture({ status: "resolved" }) });
    const id = await capture();
    const body = transfer();
    expect(await resolveCapture(DB, U, id, body)).toMatchObject({ ok: true, value: { id: body.transactionId } });
  });

  it("two messages for one hand-logged bill: the first links, the second books its own", async () => {
    const hand = await byHand({ date: "2026-12-03", amount: 654321 });
    const [first, second] = [await capture(), await capture()];
    const a = await resolveCapture(DB, U, first, transfer({ amount: 654321 }));
    const bodyB = transfer({ amount: 654321 });
    const b = await resolveCapture(DB, U, second, bodyB);
    expect(a).toMatchObject({ ok: true, value: { id: hand } });
    expect(b).toMatchObject({ ok: true, value: { id: bodyB.transactionId } });
  });

  it("books it when the transfer is deleted between the read and the write", async () => {
    const hand = await byHand({ date: "2026-12-04", amount: 777000 });
    const id = await capture();
    const body = transfer({ amount: 777000 });
    const racing = raceBeforeWrite(DB, async () => {
      await DB.prepare("update transactions set deleted_at = 9 where id = ?").bind(hand).run();
    });
    expect(await resolveCapture(racing, U, id, body)).toMatchObject({ ok: true, value: { id: body.transactionId } });
    expect(await row(id)).toMatchObject({ status: "resolved", transaction_id: body.transactionId });
  });
});
