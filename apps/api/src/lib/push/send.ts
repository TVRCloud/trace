// One FCM message to one device (ADR 0038, release 2): data-only, so the app's own service builds the notification
// (lock-screen privacy and channels stay the app's decision), HIGH priority so it wakes a phone in Doze.

const HOUR = 3600;
/** How long FCM holds a message for an offline phone, in seconds, by kind: a stale bill or recap is not worth showing. */
const TTL_SECONDS: Record<string, number> = { bill_due: 12 * HOUR, weekly_recap: 24 * HOUR, announcement: 24 * HOUR };
const DEFAULT_TTL_SECONDS = 6 * HOUR;

/**
 * What the phone receives. All values are strings (FCM data rules). `kind` is a notification kind, or `summary` ("N new
 * in Trace") or `test`. Title and body hold no amounts. `u` is the recipient's mark (shared/push-user-mark.ts): the phone drops a push that is not for its signed-in user.
 */
export type PushMessage = { id: string; kind: string; title: string; body: string; link: string; u: string };

/**
 * `ok`; `dead` (the device is gone or wrong for this project: delete the endpoint); `retry` (not the device's fault: keep
 * it and the row, no charge); `limited` (429: also stop sending for the rest of the run); `unauthorized` (401: our access
 * token is bad: drop the cached token, keep the row); `rejected` (FCM refuses this message for good).
 */
export type PushOutcome = "ok" | "dead" | "retry" | "limited" | "unauthorized" | "rejected";

export type FcmAuth = { projectId: string; accessToken: string };

export const ttlSeconds = (kind: string): number => TTL_SECONDS[kind] ?? DEFAULT_TTL_SECONDS;

export function buildBody(token: string, message: PushMessage) {
  return {
    message: {
      token,
      data: { id: message.id, kind: message.kind, title: message.title, body: message.body, link: message.link, u: message.u },
      // No collapse key: the phone dedupes by id, and a collapse key would drop all but the last of several different alerts.
      android: { priority: "HIGH", ttl: `${ttlSeconds(message.kind)}s` },
    },
  };
}

/**
 * Whether Google says the device itself is the problem: 404 (UNREGISTERED), a 400 naming the registration token, or a 403
 * SENDER_ID_MISMATCH (the token belongs to another Firebase project). Our payload is known good, so other 400s are not it.
 */
async function isDead(response: Response): Promise<boolean> {
  if (response.status === 404) return true;
  if (response.status !== 400 && response.status !== 403) return false;
  const text = (await response.text().catch(() => "")).toLowerCase();
  if (response.status === 403) return text.includes("sender_id_mismatch") || text.includes("senderid mismatch");
  return text.includes("registration token") || text.includes("message.token");
}

/** Sends one message. Never throws and never logs; the token and the body stay out of every message it makes. */
export async function sendPush(auth: FcmAuth, token: string, message: PushMessage, fetcher: typeof fetch = fetch): Promise<PushOutcome> {
  try {
    const response = await fetcher(`https://fcm.googleapis.com/v1/projects/${encodeURIComponent(auth.projectId)}/messages:send`, {
      method: "POST",
      headers: { authorization: `Bearer ${auth.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify(buildBody(token, message)),
    });
    if (response.ok) return "ok";
    if (await isDead(response)) return "dead";
    if (response.status === 401) return "unauthorized";
    if (response.status === 429) return "limited";
    // Other 403s and 5xx are on Google's side or ours: keep the endpoint and the row, and try again.
    return response.status >= 500 || response.status === 403 ? "retry" : "rejected";
  } catch {
    return "retry";
  }
}
