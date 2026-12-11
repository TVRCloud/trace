/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database } from "@cloudflare/workers-types";
import { createAccountSchema, updateAccountSchema } from "@trace/shared/accounts";
import { newId } from "@trace/shared";
import { getPlatformProxy } from "wrangler";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createAccount, listAccounts, updateAccount } from "./accounts.service";

// The account's bank (ADR 0028 amendment) against a real local D1: migration 0015's backfill, then the rule that a
// limit is shared only within one bank. No server is started.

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
  network: "visa",
  nameOnCard: null,
  lastFour: null,
  creditLimit: 3_000_000,
  billDay: null,
  dueDay: null,
  shareLimitWith: null,
  billTogether: false,
  ...over,
});
const create = (userId: string, name: string, institution: string | null, over: Record<string, unknown> = {}) =>
  createAccount(
    DB,
    userId,
    createAccountSchema.parse({ id: newId(), name, type: "credit_card", institution, card: card(over) }),
  );
const must = <T>(r: { ok: true; value: T } | { ok: false; error: string }) => {
  if (!r.ok) throw new Error(r.error);
  return r.value;
};
const MISMATCH = { ok: false, error: "BANK_MISMATCH" };

describe("migration 0015 on existing accounts", () => {
  it("guesses the bank from clear names on bank, savings and card accounts, and leaves the rest null", async () => {
    await apply(migrations.filter((f) => f < "0015"));
    await user("old");
    const rows: [string, string, string][] = [
      ["a1", "HDFC Regalia", "credit_card"],
      ["a2", "icici savings", "savings"],
      ["a3", "SBI SimplyClick", "credit_card"],
      ["a4", "Axis salary", "bank"],
      ["a5", "Amex Platinum", "credit_card"],
      ["a6", "My RuPay card", "credit_card"],
      ["a7", "HDFC wallet", "wallet"],
      ["a8", "Cash", "cash"],
      ["a9", "Taxis Wallet", "bank"],
      ["b1", "HDFC-Card", "credit_card"],
      ["b2", "American Express Gold", "credit_card"],
      // One pre-existing line holding cards the guess would put in two banks: both go back to no bank.
      ["m1", "HDFC Millennia", "credit_card"],
      ["m2", "ICICI RuPay", "credit_card"],
      ["m3", "Plain card", "credit_card"],
    ];
    const now = Date.now();
    for (const [id, name, type] of rows) {
      await DB.prepare("insert into accounts (id, user_id, name, type, opening_balance, sort_order, created_at, updated_at) values (?, 'old', ?, ?, 0, 0, ?, ?)")
        .bind(id, name, type, now, now)
        .run();
    }
    // Every card on a line; m1, m2 and m3 share the line "mixed", b1 and a1 keep lines of their own.
    const lines: [string, string][] = [["a1", "a1"], ["a3", "a3"], ["a5", "a5"], ["a6", "a6"], ["b1", "b1"], ["b2", "b2"], ["m1", "mixed"], ["m2", "mixed"], ["m3", "mixed"]];
    for (const [account, line] of lines) {
      await DB.prepare("insert or ignore into credit_lines (id, user_id, created_at, updated_at) values (?, 'old', ?, ?)").bind(line, now, now).run();
      await DB.prepare("insert into account_cards (account_id, user_id, credit_line_id, updated_at) values (?, 'old', ?, ?)").bind(account, line, now).run();
    }

    await apply(migrations.filter((f) => f >= "0015"));

    const got = (await DB.prepare("select id, institution, updated_at from accounts where user_id = 'old' order by id").all()).results;
    expect(Object.fromEntries(got.map((r) => [r.id, r.institution]))).toEqual({
      a1: "hdfc",
      a2: "icici",
      a3: "sbi",
      a4: "axis",
      a5: "amex",
      a6: null,
      a7: null,
      a8: null,
      // Whole words only: "Taxis" is not Axis.
      a9: null,
      b1: "hdfc",
      b2: "amex",
      // A line that would hold two banks is cleared, so no shared line starts out mixed.
      m1: null,
      m2: null,
      m3: null,
    });
    // The backfill is not an edit: open forms on another device do not see a conflict.
    expect(got.every((r) => r.updated_at === now)).toBe(true);
  });
});

describe("institution on accounts", () => {
  it("is stored on create, returned, changed and cleared on edit", async () => {
    await user("i1");
    const bank = must(await createAccount(DB, "i1", createAccountSchema.parse({ id: newId(), name: "Salary", type: "bank", institution: "kotak" })));
    expect(bank.institution).toBe("kotak");
    const none = must(await createAccount(DB, "i1", createAccountSchema.parse({ id: newId(), name: "Cash", type: "cash" })));
    expect(none.institution).toBeNull();
    expect(must(await updateAccount(DB, "i1", bank.id, updateAccountSchema.parse({ institution: "hdfc" }))).institution).toBe("hdfc");
    expect(must(await updateAccount(DB, "i1", bank.id, updateAccountSchema.parse({ institution: null }))).institution).toBeNull();
    expect((await listAccounts(DB, "i1")).map((a) => a.institution)).toEqual([null, null]);
  });
});

describe("a shared limit stays within one bank", () => {
  it("lets a card of the same bank share on create", async () => {
    await user("s1");
    const mc = must(await create("s1", "HDFC Mastercard", "hdfc"));
    const ru = must(await create("s1", "HDFC RuPay", "hdfc", { shareLimitWith: mc.id, creditLimit: null }));
    expect(ru.card!.creditLineId).toBe(mc.card!.creditLineId);
  });

  it("refuses a card of another bank on create", async () => {
    await user("s2");
    const mc = must(await create("s2", "HDFC Mastercard", "hdfc"));
    expect(await create("s2", "SBI card", "sbi", { shareLimitWith: mc.id })).toEqual(MISMATCH);
    expect(await listAccounts(DB, "s2")).toHaveLength(1);
  });

  it("allows it when either bank is not known (old data)", async () => {
    await user("s3");
    const unknown = must(await create("s3", "Old card", null));
    must(await create("s3", "HDFC RuPay", "hdfc", { shareLimitWith: unknown.id }));
    const hdfc = must(await create("s3", "HDFC Regalia", "hdfc"));
    must(await create("s3", "No bank", null, { shareLimitWith: hdfc.id }));
  });

  it("refuses a third bank on a line where the card picked has no bank but another card does", async () => {
    await user("s4");
    const unknown = must(await create("s4", "Old card", null));
    must(await create("s4", "HDFC RuPay", "hdfc", { shareLimitWith: unknown.id }));
    expect(await create("s4", "SBI card", "sbi", { shareLimitWith: unknown.id })).toEqual(MISMATCH);
  });

  it("refuses moving a card onto another bank's line on edit, and allows the same bank", async () => {
    await user("s5");
    const hdfc = must(await create("s5", "HDFC", "hdfc"));
    const sbi = must(await create("s5", "SBI", "sbi"));
    const hdfc2 = must(await create("s5", "HDFC 2", "hdfc"));
    expect(await updateAccount(DB, "s5", sbi.id, updateAccountSchema.parse({ card: card({ shareLimitWith: hdfc.id }) }))).toEqual(MISMATCH);
    const joined = must(await updateAccount(DB, "s5", hdfc2.id, updateAccountSchema.parse({ card: card({ shareLimitWith: hdfc.id }) })));
    expect(joined.card!.creditLineId).toBe(hdfc.card!.creditLineId);
  });

  it("refuses a new bank while the card stays on a shared line, unless it leaves the line in the same edit", async () => {
    await user("s6");
    const mc = must(await create("s6", "HDFC Mastercard", "hdfc"));
    const ru = must(await create("s6", "HDFC RuPay", "hdfc", { shareLimitWith: mc.id }));
    expect(await updateAccount(DB, "s6", ru.id, updateAccountSchema.parse({ institution: "sbi" }))).toEqual(MISMATCH);
    expect(
      await updateAccount(DB, "s6", ru.id, updateAccountSchema.parse({ institution: "sbi", card: card({ shareLimitWith: mc.id }) })),
    ).toEqual(MISMATCH);
    const left = must(await updateAccount(DB, "s6", ru.id, updateAccountSchema.parse({ institution: "sbi", card: card() })));
    expect(left.institution).toBe("sbi");
    expect(left.card!.creditLineId).not.toBe(mc.card!.creditLineId);
  });

  it("lets a card on a line of its own change bank, and a shared card clear its bank", async () => {
    await user("s7");
    const solo = must(await create("s7", "Solo", "hdfc"));
    expect(must(await updateAccount(DB, "s7", solo.id, updateAccountSchema.parse({ institution: "icici" }))).institution).toBe("icici");
    const mc = must(await create("s7", "ICICI Mastercard", "icici", { shareLimitWith: solo.id }));
    expect(must(await updateAccount(DB, "s7", mc.id, updateAccountSchema.parse({ institution: null }))).institution).toBeNull();
  });
});
