/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { type Account, createAccountSchema, creditLines, updateAccountSchema } from "@trace/shared/accounts";
import { newId } from "@trace/shared";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createAccount, deleteAccount, listAccounts, updateAccount } from "./accounts.service";

// Credit lines (ADR 0028) against a real local D1: the migrations as shipped, then the service. No server is started.

const DRIZZLE = join(import.meta.dirname, "../../../drizzle");
const migrations = readdirSync(DRIZZLE).filter((f) => f.endsWith(".sql")).sort();

let dir: string;
let dispose: () => Promise<void>;
let DB: D1Database;

async function apply(files: string[]) {
  for (const file of files) {
    const statements = readFileSync(join(DRIZZLE, file), "utf8").split("--> statement-breakpoint");
    for (const sql of statements) if (sql.trim()) await DB.prepare(sql).run();
  }
}

const user = async (id: string) =>
  DB.prepare("insert into user (id, name, email) values (?, ?, ?)").bind(id, id, `${id}@example.com`).run();

beforeAll(async () => {
  dir = mkdtempSync(join(tmpdir(), "trace-d1-"));
  const proxy = await getPlatformProxy<{ DB: D1Database }>({ configPath: join(DRIZZLE, "../wrangler.jsonc"), persist: { path: dir } });
  DB = proxy.env.DB;
  dispose = proxy.dispose;
}, 60_000);

afterAll(async () => {
  await dispose?.();
  rmSync(dir, { recursive: true, force: true });
});

const card = (over: Record<string, unknown> = {}) => ({
  network: "mastercard",
  nameOnCard: null,
  lastFour: null,
  creditLimit: 3_000_000,
  billDay: null,
  dueDay: null,
  shareLimitWith: null,
  billTogether: false,
  ...over,
});
const create = (userId: string, name: string, over: Record<string, unknown> = {}, openingBalance = 0) => {
  const id = newId();
  return createAccount(
    DB,
    userId,
    createAccountSchema.parse({ id, name, type: "credit_card", openingBalance, color: null, card: card(over), matchDigits: [] }),
  );
};
const must = <T>(r: { ok: true; value: T } | { ok: false; error: string }) => {
  if (!r.ok) throw new Error(r.error);
  return r.value;
};
const lineRows = async (userId: string) =>
  (await DB.prepare("select id, credit_limit, bill_day, due_day from credit_lines where user_id = ?").bind(userId).all()).results;

describe("the migrations on data from before credit lines", () => {
  it("gives every existing card a line of its own with its limit and days, and drops the card's own limit", async () => {
    // The database as it was at 0006: a card with a limit and bill days.
    await apply(migrations.filter((f) => f < "0007"));
    await user("old");
    const now = Date.now();
    await DB.prepare("insert into accounts (id, user_id, name, type, opening_balance, sort_order, created_at, updated_at) values (?, 'old', 'Old card', 'credit_card', -50000, 0, ?, ?)").bind("card-old", now, now).run();
    await DB.prepare("insert into accounts (id, user_id, name, type, opening_balance, sort_order, created_at, updated_at) values (?, 'old', 'Savings', 'bank', 100000, 1, ?, ?)").bind("bank-old", now, now).run();
    await DB.prepare("insert into account_cards (account_id, user_id, network, last_four, credit_limit, bill_day, due_day, updated_at) values ('card-old', 'old', 'visa', '4242', 15000000, 5, 25, ?)").bind(now).run();

    await apply(migrations.filter((f) => f >= "0007"));

    const accounts = must({ ok: true, value: await listAccounts(DB, "old") });
    const migrated = accounts.find((a) => a.id === "card-old")!;
    expect(migrated.card).toEqual({ network: "visa", nameOnCard: null, lastFour: "4242", creditLimit: 15_000_000, billDay: 5, dueDay: 25, creditLineId: "card-old", billTogether: false });
    expect(accounts.find((a) => a.id === "bank-old")!.card).toBeNull();
    const columns = (await DB.prepare("pragma table_info(account_cards)").all()).results.map((c) => c.name);
    expect(columns).not.toContain("credit_limit");
    expect(columns).toContain("credit_line_id");
  });
});

describe("credit lines", () => {
  it("puts a RuPay variant on the Mastercard's limit: one limit, used once", async () => {
    await user("u1");
    const mc = must(await create("u1", "Mastercard", {}, -1_200_000));
    const rupay = must(await create("u1", "RuPay", { network: "rupay", creditLimit: null, shareLimitWith: mc.id }, -800_000));
    expect(rupay.card).toMatchObject({ creditLimit: 3_000_000, creditLineId: mc.card!.creditLineId });
    const lines = creditLines(await listAccounts(DB, "u1"));
    expect(lines).toHaveLength(1);
    expect(lines[0]).toMatchObject({ limit: 3_000_000, used: 2_000_000, available: 1_000_000, shared: true });
    expect(await lineRows("u1")).toHaveLength(1);
  });

  it("editing the limit on one card changes it for every card on the line", async () => {
    await user("u2");
    const mc = must(await create("u2", "Mastercard"));
    const rupay = must(await create("u2", "RuPay", { shareLimitWith: mc.id }));
    must(await updateAccount(DB, "u2", rupay.id, updateAccountSchema.parse({ card: card({ creditLimit: 5_000_000, shareLimitWith: mc.id }) })));
    const all = await listAccounts(DB, "u2");
    expect(all.map((a) => a.card?.creditLimit)).toEqual([5_000_000, 5_000_000]);
  });

  it("keeps each card's own bill, or one bill for the cards that say so", async () => {
    await user("u3");
    const mc = must(await create("u3", "Mastercard", { billDay: 5, dueDay: 25 }));
    const together = must(await create("u3", "RuPay", { shareLimitWith: mc.id, billTogether: true, billDay: 8, dueDay: 28 }));
    const own = must(await create("u3", "Third", { shareLimitWith: mc.id, billTogether: false, billDay: 12, dueDay: 2 }));
    let all = await listAccounts(DB, "u3");
    const by = (id: string) => all.find((a) => a.id === id)!.card!;
    expect([by(mc.id).billDay, by(together.id).billDay, by(own.id).billDay]).toEqual([5, 8, 12]);
    expect(by(together.id).billTogether).toBe(true);
    // Moving the RuPay's days moves the line's, so every card on that bill follows.
    must(await updateAccount(DB, "u3", together.id, updateAccountSchema.parse({ card: card({ shareLimitWith: mc.id, billTogether: true, billDay: 9, dueDay: 29 }) })));
    all = await listAccounts(DB, "u3");
    expect([by(together.id).billDay, by(together.id).dueDay, by(own.id).billDay]).toEqual([9, 29, 12]);
  });

  it("leaving a shared limit gives the card a line of its own; the other card keeps the old one", async () => {
    await user("u4");
    const mc = must(await create("u4", "Mastercard"));
    const rupay = must(await create("u4", "RuPay", { shareLimitWith: mc.id }));
    must(await updateAccount(DB, "u4", rupay.id, updateAccountSchema.parse({ card: card({ creditLimit: 1_000_000 }) })));
    const all = await listAccounts(DB, "u4");
    expect(all.find((a) => a.id === mc.id)!.card).toMatchObject({ creditLimit: 3_000_000 });
    expect(all.find((a) => a.id === rupay.id)!.card).toMatchObject({ creditLimit: 1_000_000, billTogether: false });
    expect(all[0]!.card!.creditLineId).not.toBe(all[1]!.card!.creditLineId);
    expect(await lineRows("u4")).toHaveLength(2);
  });

  it("moving a card onto another line drops the line it leaves empty", async () => {
    await user("u5");
    const a = must(await create("u5", "A", { creditLimit: 1_000_000 }));
    const b = must(await create("u5", "B", { creditLimit: 9_000_000 }));
    expect(await lineRows("u5")).toHaveLength(2);
    must(await updateAccount(DB, "u5", a.id, updateAccountSchema.parse({ card: card({ shareLimitWith: b.id, creditLimit: null }) })));
    expect(await lineRows("u5")).toHaveLength(1);
    expect((await listAccounts(DB, "u5")).map((x) => x.card?.creditLimit)).toEqual([9_000_000, 9_000_000]);
  });

  it("joining a line with a limit typed sets that line's limit for every card; none typed leaves it", async () => {
    await user("u11");
    const a = must(await create("u11", "A", { creditLimit: 1_000_000 }));
    const b = must(await create("u11", "B", { shareLimitWith: a.id, creditLimit: null }));
    expect(b.card!.creditLimit).toBe(1_000_000);
    const c = must(await create("u11", "C", { shareLimitWith: a.id, creditLimit: 2_000_000 }));
    expect(c.card!.creditLimit).toBe(2_000_000);
    expect((await listAccounts(DB, "u11")).map((x) => x.card!.creditLimit)).toEqual([2_000_000, 2_000_000, 2_000_000]);
  });

  it("clearing both days of a shared bill clears them on the line", async () => {
    await user("u12");
    const mc = must(await create("u12", "Mastercard"));
    const ru = must(await create("u12", "RuPay", { shareLimitWith: mc.id, billTogether: true, billDay: 5, dueDay: 25 }));
    expect(ru.card).toMatchObject({ billDay: 5, dueDay: 25 });
    const cleared = must(await updateAccount(DB, "u12", ru.id, updateAccountSchema.parse({ card: card({ shareLimitWith: mc.id, billTogether: true, billDay: null, dueDay: null }) })));
    expect(cleared.card).toMatchObject({ billDay: null, dueDay: null });
  });

  it("a card whose only other card on the limit is closed keeps its line when its limit changes", async () => {
    await user("u13");
    const old = must(await create("u13", "Old"));
    const now = must(await create("u13", "New", { shareLimitWith: old.id }));
    must(await updateAccount(DB, "u13", old.id, updateAccountSchema.parse({ archived: true })));
    const edited = must(await updateAccount(DB, "u13", now.id, updateAccountSchema.parse({ card: card({ creditLimit: 4_000_000 }) })));
    // Still on the same line as the closed card (its owed money still uses the limit), now with the new limit.
    expect(edited.card).toMatchObject({ creditLimit: 4_000_000, creditLineId: old.card!.creditLineId });
    expect(await lineRows("u13")).toHaveLength(1);
  });

  it("refuses to share with something that is not one of the person's own cards", async () => {
    await user("u6");
    await user("u7");
    const theirs = must(await create("u7", "Theirs"));
    const bank = must(await createAccount(DB, "u6", createAccountSchema.parse({ id: newId(), name: "Bank", type: "bank", openingBalance: 0, color: null, card: null, matchDigits: [] })));
    const mine = must(await create("u6", "Mine"));
    expect(await create("u6", "X", { shareLimitWith: theirs.id })).toEqual({ ok: false, error: "BAD_LINK" });
    expect(await create("u6", "Y", { shareLimitWith: bank.id })).toEqual({ ok: false, error: "BAD_LINK" });
    expect(await create("u6", "Z", { shareLimitWith: newId() })).toEqual({ ok: false, error: "BAD_LINK" });
    const self = await updateAccount(DB, "u6", mine.id, updateAccountSchema.parse({ card: card({ shareLimitWith: mine.id }) }));
    expect(self).toEqual({ ok: false, error: "BAD_LINK" });
    // Nothing leaked into the other person's line.
    expect(await lineRows("u7")).toHaveLength(1);
  });

  it("deleting a card keeps the line while another card is on it, and removes it with the last one", async () => {
    await user("u8");
    const mc = must(await create("u8", "Mastercard"));
    const rupay = must(await create("u8", "RuPay", { shareLimitWith: mc.id }));
    must(await deleteAccount(DB, "u8", rupay.id));
    expect(await lineRows("u8")).toHaveLength(1);
    expect((await listAccounts(DB, "u8"))[0]!.card).toMatchObject({ creditLimit: 3_000_000 });
    must(await deleteAccount(DB, "u8", mc.id));
    expect(await lineRows("u8")).toHaveLength(0);
  });

  it("a retried create returns the card it already made", async () => {
    await user("u9");
    const id = newId();
    const input = createAccountSchema.parse({ id, name: "Once", type: "credit_card", openingBalance: 0, color: null, card: card(), matchDigits: [] });
    const first = must(await createAccount(DB, "u9", input));
    const again = await createAccount(DB, "u9", input);
    expect(again.ok && again.value.id).toBe(first.id);
    expect(await lineRows("u9")).toHaveLength(1);
  });

  it("lists nothing of another person's lines", async () => {
    await user("u10");
    must(await create("u10", "Solo"));
    const mine: Account[] = await listAccounts(DB, "u10");
    expect(mine).toHaveLength(1);
    expect(creditLines(mine)).toHaveLength(1);
  });
});
