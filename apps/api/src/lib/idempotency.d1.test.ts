import type { D1Database } from "@cloudflare/workers-types";
import { type Context, Hono } from "hono";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { startD1 } from "../test/d1-harness";
import { IDEMPOTENCY_CLAIM_MS, IDEMPOTENCY_TTL_MS, MAX_STORED_BODY, PRUNE_BATCH, canonicalBody, idempotent, pruneIdempotencyKeys } from "./idempotency";

// Idempotency-Key (ADR 0032 amendment 2026-12-21) against a real local D1: a retry gets the first answer back, a key
// used for something else is refused, a running one is told to wait, answers that can change are not kept.

let DB: D1Database;
let dispose: () => Promise<void>;
let runs = 0;
let nextStatus = 200;
let nextBody: unknown = { ok: true };
let gate: Promise<void> | null = null;

const app = new Hono<{ Bindings: { DB: D1Database }; Variables: { user: { id: string } } }>();
app.use("*", async (c, next) => {
  c.set("user", { id: c.req.header("x-test-user") ?? "u1" });
  await next();
});
app.use("*", idempotent as never);
const KEYED = "/api/admin/announcements"; // kind idempotency-key
const PLAIN = "/api/transactions"; // kind client-id
const handler = async (c: Context) => {
  runs += 1;
  if (gate) await gate;
  if (nextStatus === 204) return c.body(null, 204);
  return c.json(nextBody, nextStatus as 200);
};
app.post(KEYED, handler);
app.post(PLAIN, handler);
app.get(KEYED, (c) => c.json({ read: true }));

const send = (key: string | null, body: unknown = { n: 1 }, user = "u1", path = KEYED, extra: Record<string, string> = {}) =>
  app.request(
    path,
    {
      method: "POST",
      headers: { "content-type": "application/json", "x-test-user": user, ...(key === null ? {} : { "idempotency-key": key }), ...extra },
      body: JSON.stringify(body),
    },
    { DB },
  );
/** Waits until the handler is running (it is held at the gate), however slow the machine. */
const untilRunning = async () => {
  for (let i = 0; i < 200 && runs === 0; i++) await new Promise((r) => setTimeout(r, 25));
};
const rows = async () => (await DB.prepare("select count(*) as n from idempotency_keys").first<{ n: number }>())!.n;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values ('u1', 'u1', 'u1@example.com'), ('u2', 'u2', 'u2@example.com')"),
  ]);
}, 60_000);
afterAll(async () => {
  await dispose?.();
});
beforeEach(async () => {
  runs = 0;
  nextStatus = 200;
  nextBody = { ok: true };
  gate = null;
  await DB.prepare("delete from idempotency_keys").run();
});

describe("idempotent", () => {
  it("runs once and replays the stored answer with Idempotent-Replayed", async () => {
    nextStatus = 201;
    nextBody = { id: "a" };
    const first = await send("k1");
    expect(first.status).toBe(201);
    expect(first.headers.get("idempotent-replayed")).toBeNull();
    nextBody = { id: "changed" };
    const again = await send("k1");
    expect(again.status).toBe(201);
    expect(again.headers.get("idempotent-replayed")).toBe("true");
    expect(await again.json()).toEqual({ id: "a" });
    expect(runs).toBe(1);
  });

  it("replays an empty 204", async () => {
    nextStatus = 204;
    expect((await send("k204")).status).toBe(204);
    const again = await send("k204");
    expect(again.status).toBe(204);
    expect(again.headers.get("idempotent-replayed")).toBe("true");
    expect(runs).toBe(1);
  });

  it("does not store a 400: a failed answer is not kept, a retry runs again", async () => {
    nextStatus = 400;
    nextBody = { code: "VALIDATION_ERROR", message: "x" };
    await send("k400");
    expect(await rows()).toBe(0);
    expect((await send("k400")).headers.get("idempotent-replayed")).toBeNull();
    expect(runs).toBe(2);
  });

  it("passes every other route straight through, even with a reused key and a different body", async () => {
    const plain = (body: unknown) => send("same-key", body, "u1", PLAIN);
    const a = await plain({ n: 1 });
    const b = await plain({ n: 2 });
    const c = await plain({ n: 1 });
    expect([a.status, b.status, c.status]).toEqual([200, 200, 200]);
    expect(c.headers.get("idempotent-replayed")).toBeNull();
    expect(runs).toBe(3);
    expect(await rows()).toBe(0);
    expect((await send("a b", { n: 1 }, "u1", PLAIN)).status).toBe(200);
  });

  it("hashes a canonical body: key order and escapes do not matter, other data does", async () => {
    expect(canonicalBody('{"b":1,"a":{"d":"x\\/y","c":[2,1]}}')).toBe(canonicalBody('{ "a": {"c":[2,1], "d":"x/y"}, "b": 1 }'));
    expect(canonicalBody('{"a":[1,2]}')).not.toBe(canonicalBody('{"a":[2,1]}'));
    expect(canonicalBody("not json")).toBe("not json");
    await send("canon", { a: 1, b: 2 });
    const again = await app.request(KEYED, { method: "POST", headers: { "content-type": "application/json", "idempotency-key": "canon" }, body: '{\n "b": 2, "a": 1 }' }, { DB });
    expect(again.headers.get("idempotent-replayed")).toBe("true");
  });

  it("is 422 when the key comes with another body, path or base header", async () => {
    await send("k2");
    for (const res of [await send("k2", { n: 2 }), await send("k2", { n: 1 }, "u1", `${KEYED}?x=1`), await send("k2", { n: 1 }, "u1", KEYED, { "x-base-updated-at": "5" })]) {
      expect(res.status).toBe(422);
      expect(((await res.json()) as { code: string }).code).toBe("IDEMPOTENCY_KEY_REUSED");
    }
    expect(runs).toBe(1);
  });

  it("is 503 IDEMPOTENCY_IN_PROGRESS while the first try runs, then replays", async () => {
    let release!: () => void;
    gate = new Promise((r) => (release = r));
    const first = send("k3");
    await untilRunning();
    const second = await send("k3");
    expect(second.status).toBe(503);
    expect(((await second.json()) as { code: string }).code).toBe("IDEMPOTENCY_IN_PROGRESS");
    expect(second.headers.get("retry-after")).toBe("1");
    release();
    expect((await first).status).toBe(200);
    const third = await send("k3");
    expect(third.headers.get("idempotent-replayed")).toBe("true");
    expect(runs).toBe(1);
  });

  it("takes over a claim that was abandoned", async () => {
    await DB.prepare("insert into idempotency_keys (user_id, key, method, path, request_hash, created_at) values ('u1', 'dead', 'POST', '/api/admin/announcements', 'x', ?)")
      .bind(Date.now() - IDEMPOTENCY_CLAIM_MS - 1000)
      .run();
    // A different request with that key is refused as reuse; only the same request takes an abandoned claim over.
    expect((await send("dead")).status).toBe(422);
    const first = await send("fresh");
    expect(first.status).toBe(200);
    await DB.prepare("update idempotency_keys set status = null, response_body = null, created_at = ? where key = 'fresh'")
      .bind(Date.now() - IDEMPOTENCY_CLAIM_MS - 1000)
      .run();
    const retry = await send("fresh");
    expect(retry.status).toBe(200);
    expect(retry.headers.get("idempotent-replayed")).toBeNull();
    expect(runs).toBe(2);
  });

  it("does not store any non-2xx: the claim is released and a retry runs again", async () => {
    for (const status of [500, 503, 409, 429, 408, 404, 422]) {
      nextStatus = status;
      expect((await send(`k${status}`)).status).toBe(status);
      expect(await rows()).toBe(0);
    }
    nextStatus = 200;
    expect((await send("k500")).status).toBe(200);
    expect(runs).toBe(8);
  });

  it("does not store an answer over the size cap, and still answers it", async () => {
    nextBody = { big: "x".repeat(MAX_STORED_BODY + 10) };
    const res = await send("kbig");
    expect(res.status).toBe(200);
    expect(await rows()).toBe(0);
    await send("kbig");
    expect(runs).toBe(2);
  });

  it("takes a claim over after 15 seconds and not before", async () => {
    expect(IDEMPOTENCY_CLAIM_MS).toBe(15_000);
    await send("slow");
    await DB.prepare("update idempotency_keys set status = null, response_body = null, created_at = ? where key = 'slow'").bind(Date.now() - 10_000).run();
    expect((await send("slow")).status).toBe(503);
    await DB.prepare("update idempotency_keys set created_at = ? where key = 'slow'").bind(Date.now() - 16_000).run();
    expect((await send("slow")).status).toBe(200);
  });

  it("changes nothing without the header, and for reads", async () => {
    await send(null);
    await send(null);
    expect(runs).toBe(2);
    expect(await rows()).toBe(0);
    expect((await app.request(KEYED, { headers: { "idempotency-key": "r" } }, { DB })).status).toBe(200);
    expect(await rows()).toBe(0);
  });

  it("refuses a malformed key with 400", async () => {
    for (const key of ["", "a b", "x".repeat(256), "é"]) {
      const res = await send(key);
      expect(res.status).toBe(400);
    }
    expect(runs).toBe(0);
    expect((await send("x".repeat(255))).status).toBe(200);
  });

  it("keeps keys apart per person", async () => {
    await send("same", { n: 1 }, "u1");
    const other = await send("same", { n: 9 }, "u2");
    expect(other.status).toBe(200);
    expect(other.headers.get("idempotent-replayed")).toBeNull();
    expect(runs).toBe(2);
    expect(await rows()).toBe(2);
  });

  it("two tries at once run the handler once", async () => {
    let release!: () => void;
    gate = new Promise((r) => (release = r));
    const [a, b] = [send("race"), send("race")];
    await untilRunning();
    await new Promise((r) => setTimeout(r, 300));
    release();
    const statuses = [(await a).status, (await b).status].sort();
    expect(statuses).toEqual([200, 503]);
    expect(runs).toBe(1);
  });
});

describe("pruneIdempotencyKeys", () => {
  const insert = (key: string, createdAt: number) =>
    DB.prepare("insert into idempotency_keys (user_id, key, method, path, request_hash, status, response_body, created_at) values ('u1', ?, 'POST', '/p', 'h', 200, '{}', ?)").bind(key, createdAt);

  it("removes rows older than 24 hours and keeps newer ones", async () => {
    const now = Date.now();
    await DB.batch([insert("old", now - IDEMPOTENCY_TTL_MS - 1000), insert("new", now - 1000)]);
    expect(await pruneIdempotencyKeys(DB, now)).toBe(1);
    expect((await DB.prepare("select key from idempotency_keys").all()).results).toEqual([{ key: "new" }]);
  });

  it("removes at most one batch a run", async () => {
    const now = Date.now();
    await DB.prepare(
      "with recursive n(i) as (select 0 union all select i + 1 from n where i < ?1) insert into idempotency_keys (user_id, key, method, path, request_hash, status, response_body, created_at) select 'u1', 'o' || i, 'POST', '/p', 'h', 200, '{}', ?2 - i from n",
    )
      .bind(PRUNE_BATCH + 4, now - IDEMPOTENCY_TTL_MS - 1000)
      .run();
    expect(await pruneIdempotencyKeys(DB, now)).toBe(PRUNE_BATCH);
    expect(await rows()).toBe(5);
  });

  it("is removed with the person", async () => {
    await insert("gone", Date.now()).run();
    await DB.prepare("pragma foreign_keys = on").run();
    await DB.prepare("insert into user (id, name, email) values ('u3', 'u3', 'u3@example.com')").run();
    await DB.prepare("insert into idempotency_keys (user_id, key, method, path, request_hash, created_at) values ('u3', 'k', 'POST', '/p', 'h', 1)").run();
    await DB.prepare("delete from user where id = 'u3'").run();
    expect((await DB.prepare("select count(*) as n from idempotency_keys where user_id = 'u3'").first<{ n: number }>())!.n).toBe(0);
  });
});
