import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { fakeGoogle, testPrivateKey } from "../../test/push-key";
import { startD1 } from "../../test/d1-harness";
import { fcmConfig, forgetAccessToken, getAccessToken } from "./fcm";

// The FCM access token: kept in memory and in the one push_state row, renewed under five minutes before it ends.

let DB: D1Database;
let dispose: () => Promise<void>;
let config: NonNullable<ReturnType<typeof fcmConfig>>;
const NOW = 1_800_000_000_000;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  config = { projectId: "proj", clientEmail: "svc@proj.iam.gserviceaccount.com", privateKey: await testPrivateKey() };
}, 60_000);
afterAll(async () => {
  await dispose?.();
});
beforeEach(async () => {
  forgetAccessToken();
  await DB.prepare("delete from push_state").run();
});

describe("fcmConfig", () => {
  it("is null unless all three secrets are set", () => {
    expect(fcmConfig({})).toBeNull();
    expect(fcmConfig({ FCM_PROJECT_ID: "p", FCM_CLIENT_EMAIL: "e" })).toBeNull();
    expect(fcmConfig({ FCM_PROJECT_ID: "p", FCM_CLIENT_EMAIL: "e", FCM_PRIVATE_KEY: "k" })).toEqual({ projectId: "p", clientEmail: "e", privateKey: "k" });
  });
});

describe("getAccessToken", () => {
  it("exchanges a signed JWT once, then answers from memory", async () => {
    const google = fakeGoogle();
    const first = await getAccessToken(DB, config, NOW, google.fetch);
    expect(first).toMatchObject({ token: "fake-access-token", fetches: 1, queries: 2 });
    const second = await getAccessToken(DB, config, NOW + 60_000, google.fetch);
    expect(second).toMatchObject({ token: "fake-access-token", fetches: 0, queries: 0 });
    expect(google.tokenCalls).toBe(1);
  });

  it("keeps it in the single push_state row, so a cold isolate reads it with one query and no fetch", async () => {
    const google = fakeGoogle();
    await getAccessToken(DB, config, NOW, google.fetch);
    expect((await DB.prepare("select id, expires_at from push_state").all()).results).toEqual([{ id: 1, expires_at: NOW + 3_600_000 }]);
    forgetAccessToken();
    expect(await getAccessToken(DB, config, NOW + 10 * 60_000, google.fetch)).toMatchObject({ token: "fake-access-token", fetches: 0, queries: 1 });
    expect(google.tokenCalls).toBe(1);
  });

  it("renews when under five minutes are left, and replaces the row", async () => {
    const google = fakeGoogle();
    await getAccessToken(DB, config, NOW, google.fetch);
    const renewed = await getAccessToken(DB, config, NOW + 3_600_000 - 4 * 60_000, google.fetch);
    expect(renewed.fetches).toBe(1);
    expect(google.tokenCalls).toBe(2);
    expect((await DB.prepare("select count(*) n from push_state").first<{ n: number }>())?.n).toBe(1);
  });

  it("throws when Google refuses, and stores nothing", async () => {
    const refuse = (async () => new Response("{}", { status: 401 })) as unknown as typeof fetch;
    await expect(getAccessToken(DB, config, NOW, refuse)).rejects.toThrow("fcm token exchange failed: 401");
    expect((await DB.prepare("select count(*) n from push_state").first<{ n: number }>())?.n).toBe(0);
  });
});
