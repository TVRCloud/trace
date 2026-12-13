import type { D1Database } from "@cloudflare/workers-types";
import { fcmConfig, forgetAccessToken, getAccessToken } from "../../lib/push/fcm";
import type { FcmEnv } from "../../lib/push/fcm";
import type { PushMessage } from "../../lib/push/send";
import { pushUserMark } from "@trace/shared/push-user-mark";
import { log } from "../../lib/telemetry/log";
import { type Sent, deliverTo, endpointStatements } from "./notifications.deliver";
import { listOwnEndpoints } from "./notifications.endpoints";

// The "send me a test push" button (ADR 0038, release 2): sends now to the caller's devices and creates no inbox row.

export const TEST_MESSAGE: Omit<PushMessage, "u"> = { id: "test", kind: "test", title: "Notifications work", body: "Push is set up on this phone.", link: "/notifications" };

export type TestPushResult = { status: "not_configured" } | { status: "unavailable" } | { status: "done"; devices: number; sent: number };

/** At most ENDPOINTS_MAX fetches, one access token and one batch: well inside a request's subrequest limit. */
export async function sendTestPush(d1: D1Database, env: FcmEnv, userId: string, fetcher: typeof fetch = fetch, now = Date.now()): Promise<TestPushResult> {
  const config = fcmConfig(env);
  if (!config) return { status: "not_configured" };
  const targets = (await listOwnEndpoints(d1, userId)).map((e) => ({ id: e.id, token: e.token }));
  if (targets.length === 0) return { status: "done", devices: 0, sent: 0 };
  let outcomes;
  try {
    const access = await getAccessToken(d1, config, now, fetcher);
    outcomes = await deliverTo({ projectId: config.projectId, accessToken: access.token }, targets, { ...TEST_MESSAGE, u: await pushUserMark(userId) }, fetcher);
  } catch (error) {
    log("error", "notify.test_auth_failed", { error: error instanceof Error ? error.message : String(error) });
    return { status: "unavailable" };
  }
  const sends: Sent[] = targets.map((target, i) => ({ target, outcome: outcomes[i] ?? "retry", summary: false }));
  const { statements, unauthorized } = endpointStatements(d1, sends, now);
  if (unauthorized) forgetAccessToken();
  if (statements.length > 0) await d1.batch(statements);
  const sent = sends.filter((s) => s.outcome === "ok").length;
  log("info", "notify.test", { devices: targets.length, sent });
  return { status: "done", devices: targets.length, sent };
}
