import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../test/d1-harness";

// Deleting an account is one `delete from user` (ADR 0031). This proves, on a
// real local D1 with every migration applied and foreign keys enforced, that
// nothing of the person is left, that another person's rows are untouched, and
// that the anonymous capture_formats table survives. No server is started.


let dispose: () => Promise<void>;
let DB: D1Database;

const run = (sql: string, ...values: unknown[]) => DB.prepare(sql).bind(...values).run();
const one = async <T>(sql: string, ...values: unknown[]) => (await DB.prepare(sql).bind(...values).first<T>()) as T;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

const now = Date.now();

/** A person who owns a row in every table that holds data about a person. */
async function populate(u: string) {
  await run("insert into user (id, name, email, role) values (?, ?, ?, 'user')", u, u, `${u}@example.com`);
  await run("insert into session (id, expires_at, token, user_id, created_at, updated_at) values (?, ?, ?, ?, ?, ?)", `s-${u}`, now + 1e6, `t-${u}`, u, now, now);
  await run("insert into account (id, account_id, provider_id, user_id, password, created_at, updated_at) values (?, ?, 'credential', ?, 'hash', ?, ?)", `a-${u}`, u, u, now, now);
  await run("insert into user_settings (user_id, updated_at) values (?, ?)", u, now);
  await run("insert into categories (id, user_id, kind, name, created_at, updated_at) values (?, ?, 'expense', 'Food', ?, ?)", `cat-${u}`, u, now, now);
  await run("insert into categories (id, user_id, kind, name, parent_id, created_at, updated_at) values (?, ?, 'expense', 'Eating out', ?, ?, ?)", `sub-${u}`, u, `cat-${u}`, now, now);
  for (const [id, type] of [["bank", "bank"], ["card", "credit_card"]] as const) {
    await run("insert into accounts (id, user_id, name, type, created_at, updated_at) values (?, ?, ?, ?, ?, ?)", `${id}-${u}`, u, id, type, now, now);
  }
  await run("insert into account_match_digits (account_id, user_id, digits) values (?, ?, '1234')", `bank-${u}`, u);
  await run("insert into credit_lines (id, user_id, credit_limit, created_at, updated_at) values (?, ?, 100000, ?, ?)", `line-${u}`, u, now, now);
  await run("insert into account_cards (account_id, user_id, credit_line_id, updated_at) values (?, ?, ?, ?)", `card-${u}`, u, `line-${u}`, now);
  await run(
    "insert into transactions (id, user_id, type, amount, account_id, category_id, occurred_at, local_date, created_at, updated_at) values (?, ?, 'expense', 500, ?, ?, ?, '2026-12-01', ?, ?)",
    `tx-${u}`, u, `bank-${u}`, `cat-${u}`, now, now, now,
  );
  await run(
    "insert into transactions (id, user_id, type, amount, account_id, to_account_id, occurred_at, local_date, created_at, updated_at) values (?, ?, 'transfer', 700, ?, ?, ?, '2026-12-01', ?, ?)",
    `tr-${u}`, u, `bank-${u}`, `card-${u}`, now, now, now,
  );
  await run(
    "insert into recurring_series (id, user_id, type, amount, account_id, category_id, unit, start_date, next_due, created_at, updated_at) values (?, ?, 'expense', 900, ?, ?, 'month', '2026-12-01', '2026-12-01', ?, ?)",
    `rs-${u}`, u, `bank-${u}`, `cat-${u}`, now, now,
  );
  await run("insert into budgets (id, user_id, category_id, month, amount, created_at, updated_at) values (?, ?, ?, '2026-12', 5000, ?, ?)", `bu-${u}`, u, `cat-${u}`, now, now);
  await run("insert into notifications (id, user_id, kind, dedupe_key, title, body, link, created_at) values (?, ?, 'review_digest', 'review:2026-12-01', 't', 'b', '/review', ?)", `no-${u}`, u, now);
  await run("insert into notification_settings (user_id, updated_at) values (?, ?)", u, now);
  await run("insert into push_endpoints (id, user_id, session_id, kind, token, created_at, last_seen_at) values (?, ?, ?, 'fcm', ?, ?, ?)", `pe-${u}`, u, `s-${u}`, `push-${u}`, now, now);
  await run("insert into idempotency_keys (user_id, key, method, path, request_hash, status, response_body, created_at) values (?, 'k', 'POST', '/api/transactions', 'h', 200, '{}', ?)", u, now);
  await run("insert into category_rules (id, user_id, match, category_id, created_at) values (?, ?, 'swiggy', ?, ?)", `cr-${u}`, u, `cat-${u}`, now);
  await run(
    "insert into captures (id, user_id, channel, content_hash, received_at, local_date, parser_id, parser_version, confidence, status, account_id, created_at, updated_at) values (?, ?, 'sms', ?, ?, '2026-12-01', 'p', 6, 0.9, 'pending', ?, ?, ?)",
    `cap-${u}`, u, u.padEnd(64, "0"), now, `bank-${u}`, now, now,
  );
}

/** Every table that has a user_id column, found from the database itself so a future table is covered. */
async function userTables() {
  const tables = (await DB.prepare("select name from sqlite_master where type = 'table' and name not like 'sqlite_%' and name not like '_cf_%' and name != 'd1_migrations'").all<{ name: string }>()).results;
  const out: string[] = [];
  for (const { name } of tables) {
    const cols = (await DB.prepare(`pragma table_info('${name}')`).all<{ name: string }>()).results;
    if (cols.some((c) => c.name === "user_id")) out.push(name);
  }
  return out;
}

describe("delete from user", () => {
  it("removes every row of the person in one statement and leaves everyone else alone", async () => {
    await populate("gone");
    await populate("stays");
    // D1 enforces foreign keys: the transactions -> accounts links (no cascade) must not block the delete.
    expect(await one<{ foreign_keys: number }>("pragma foreign_keys")).toEqual({ foreign_keys: 1 });

    const tables = await userTables();
    // The fixture covers every user-owned table: a new table must be added to populate().
    for (const t of tables) expect((await one<{ n: number }>(`select count(*) n from ${t} where user_id = ?`, "gone")).n, `populate() has no row for ${t}`).toBeGreaterThan(0);

    await run("delete from user where id = ?", "gone");

    for (const t of tables) {
      expect((await one<{ n: number }>(`select count(*) n from ${t} where user_id = ?`, "gone")).n, t).toBe(0);
      expect((await one<{ n: number }>(`select count(*) n from ${t} where user_id = ?`, "stays")).n, `${t} of the other person`).toBeGreaterThan(0);
    }
    expect((await one<{ n: number }>("select count(*) n from user where id = 'gone'")).n).toBe(0);
  });

  it("keeps the anonymous capture_formats rows (no link to a person, ADR 0030)", async () => {
    await run("insert into capture_formats (id, sender, channel, parser_id, parser_version, reason, format, count, first_seen_at, last_seen_at) values ('f1', 'HDFCBK', 'sms', 'p', 6, 'not_money', 'x 9', 3, ?, ?)", now, now);
    await run("insert into user (id, name, email) values ('tmp', 'tmp', 'tmp@example.com')");
    await run("delete from user where id = 'tmp'");
    expect((await one<{ n: number }>("select count(*) n from capture_formats where id = 'f1'")).n).toBe(1);
  });

  it("keeps the admin log row and clears its actor", async () => {
    await run("insert into user (id, name, email, role) values ('adm', 'adm', 'adm@example.com', 'admin')");
    await run("insert into admin_audit (id, actor_id, action, created_at) values ('au1', 'adm', 'config.update', ?)", now);
    await run("delete from user where id = 'adm'");
    expect(await one<{ actor_id: string | null }>("select actor_id from admin_audit where id = 'au1'")).toEqual({ actor_id: null });
  });
});
