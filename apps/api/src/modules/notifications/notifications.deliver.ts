import type { D1Database, D1PreparedStatement } from "@cloudflare/workers-types";
import { type FcmAuth, type PushMessage, type PushOutcome, sendPush } from "../../lib/push/send";

// Sending a message to devices, and what each answer means for the device row (ADR 0038, release 2). Shared by the
// cron's send step and the test push. A device is charged for nothing: only an answer that says the device itself is
// gone (404, a bad token, another project's sender id) removes it. Rate limits, outages and our own credentials never do.

export type Target = { id: string; token: string };
export type Sent = { target: Target; outcome: PushOutcome; summary: boolean };

/** One fetch per device, all at once. Results keep the order of `targets`. */
export async function deliverTo(auth: FcmAuth, targets: readonly Target[], message: PushMessage, fetcher: typeof fetch = fetch): Promise<PushOutcome[]> {
  return Promise.all(targets.map((t) => sendPush(auth, t.token, message, fetcher)));
}

/**
 * The device-row writes after sending: a device that is gone is deleted, and one that got the summary is stamped
 * (`summary_at`), so it gets at most one summary a day. Everything else leaves the device alone. When any send was
 * refused with 401 (our access token), the cached token is dropped from D1 too; the caller forgets the one in memory.
 */
export function endpointStatements(d1: D1Database, sends: readonly Sent[], now: number): { statements: D1PreparedStatement[]; dead: number; unauthorized: boolean } {
  const by = new Map<string, { dead: boolean; summaryOk: boolean }>();
  for (const { target, outcome, summary } of sends) {
    const e = by.get(target.id) ?? { dead: false, summaryOk: false };
    by.set(target.id, e);
    if (outcome === "dead") e.dead = true;
    if (outcome === "ok" && summary) e.summaryOk = true;
  }
  const statements: D1PreparedStatement[] = [];
  let dead = 0;
  for (const [id, e] of by) {
    if (e.dead) {
      dead++;
      statements.push(d1.prepare("delete from push_endpoints where id = ?").bind(id));
    } else if (e.summaryOk) {
      statements.push(d1.prepare("update push_endpoints set summary_at = ?2 where id = ?1").bind(id, now));
    }
  }
  const unauthorized = sends.some((s) => s.outcome === "unauthorized");
  if (unauthorized) statements.push(d1.prepare("delete from push_state where id = 1"));
  return { statements, dead, unauthorized };
}
