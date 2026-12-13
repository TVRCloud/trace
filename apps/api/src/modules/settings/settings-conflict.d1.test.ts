import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { startD1 } from "../../test/d1-harness";
import { getSettings, updateSettings } from "./settings.service";

// Settings honour the base updatedAt like other edits (ADR 0032) on a real local D1.

let DB: D1Database;
let dispose: () => Promise<void>;
const U = "s1";

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  await DB.batch([
    DB.prepare("insert into user (id, name, email) values (?, 's1', 's1@example.com')").bind(U),
    DB.prepare("insert into user_settings (user_id, updated_at) values (?, 1000)").bind(U),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("settings edits with a base updatedAt", () => {
  it("reads updatedAt, saves from the right base and returns the new updatedAt", async () => {
    const first = await getSettings(DB, U);
    expect(first.updatedAt).toBe(1000);
    const saved = await updateSettings(DB, U, { weekStartsOn: 0 }, first.updatedAt);
    expect(saved).toMatchObject({ ok: true, value: { weekStartsOn: 0 } });
    if (!saved.ok) throw new Error("unreachable");
    expect(saved.value.updatedAt).toBeGreaterThan(1000);
    expect((await getSettings(DB, U)).updatedAt).toBe(saved.value.updatedAt);
  });

  it("answers CONFLICT with the current settings when the base is stale", async () => {
    const result = await updateSettings(DB, U, { weekStartsOn: 6, dailyLimit: 500 }, 1000);
    expect(result).toMatchObject({ ok: false, error: "CONFLICT", current: { weekStartsOn: 0, dailyLimit: null } });
    expect((await getSettings(DB, U)).dailyLimit).toBeNull();
  });

  it("treats a retry whose first try landed as a success", async () => {
    const before = await getSettings(DB, U);
    const retry = await updateSettings(DB, U, { weekStartsOn: 0 }, 1000);
    expect(retry).toMatchObject({ ok: true, value: { weekStartsOn: 0, updatedAt: before.updatedAt } });
  });

  it("without a base the edit is last-write-wins", async () => {
    expect(await updateSettings(DB, U, { dailyLimit: 700 })).toMatchObject({ ok: true, value: { dailyLimit: 700 } });
  });
});
