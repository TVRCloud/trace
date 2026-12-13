import type { D1Database } from "@cloudflare/workers-types";
import { signJwt } from "./jwt";

// The FCM access token (ADR 0038, release 2): a Google service account signs a JWT, Google swaps it for an access token
// that lasts about an hour. The token is kept in module memory and in the one `push_state` row (a cron isolate often
// starts cold), and renewed when under five minutes are left. It is a secret: never logged, never returned.

export const TOKEN_URL = "https://oauth2.googleapis.com/token";
const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const RENEW_MS = 5 * 60_000;

/** The three secrets, all optional in Bindings until the owner has made the Firebase project. */
export type FcmEnv = { FCM_PROJECT_ID?: string; FCM_CLIENT_EMAIL?: string; FCM_PRIVATE_KEY?: string };
export type FcmConfig = { projectId: string; clientEmail: string; privateKey: string };

/** The credentials, or null when any is missing (push is then off: nothing is sent and nothing is marked). */
export function fcmConfig(env: FcmEnv): FcmConfig | null {
  const { FCM_PROJECT_ID: projectId, FCM_CLIENT_EMAIL: clientEmail, FCM_PRIVATE_KEY: privateKey } = env;
  return projectId && clientEmail && privateKey ? { projectId, clientEmail, privateKey } : null;
}

type Cached = { token: string; expiresAt: number };
let memory: Cached | null = null;

/** Forgets the token held in memory (after FCM says it is no good, and between tests). */
export function forgetAccessToken(): void {
  memory = null;
}

const fresh = (c: Cached | null | undefined, now: number): c is Cached => !!c && c.expiresAt - now > RENEW_MS;

export type AccessToken = { token: string; queries: number; fetches: number };

/**
 * A valid access token: memory first, then the D1 row (1 query), then a new one from Google (1 fetch and 1 query to
 * store it). Throws when Google refuses; the caller leaves its rows pending.
 */
export async function getAccessToken(d1: D1Database, config: FcmConfig, now = Date.now(), fetcher: typeof fetch = fetch): Promise<AccessToken> {
  if (fresh(memory, now)) return { token: memory.token, queries: 0, fetches: 0 };
  const stored = await d1.prepare("select access_token as token, expires_at as expiresAt from push_state where id = 1").first<Cached>();
  if (fresh(stored, now)) {
    memory = stored;
    return { token: stored.token, queries: 1, fetches: 0 };
  }
  const iat = Math.floor(now / 1000);
  const assertion = await signJwt({ iss: config.clientEmail, scope: SCOPE, aud: TOKEN_URL, iat, exp: iat + 3600 }, config.privateKey);
  const response = await fetcher(TOKEN_URL, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!response.ok) throw new Error(`fcm token exchange failed: ${response.status}`);
  const body = (await response.json()) as { access_token?: string; expires_in?: number };
  if (!body.access_token) throw new Error("fcm token exchange returned no token");
  const next = { token: body.access_token, expiresAt: now + (body.expires_in ?? 3600) * 1000 };
  memory = next;
  await d1
    .prepare("insert into push_state (id, access_token, expires_at) values (1, ?1, ?2) on conflict (id) do update set access_token = ?1, expires_at = ?2")
    .bind(next.token, next.expiresAt)
    .run();
  return { token: next.token, queries: 2, fetches: 1 };
}
