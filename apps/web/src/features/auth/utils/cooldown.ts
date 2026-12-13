import { RESEND_COOLDOWN_SECONDS } from "@trace/shared/schemas/auth";

// The wait between two account emails (verify, reset) on the web: the server
// sends nothing for a second ask within RESEND_COOLDOWN_SECONDS (or while its
// per-address limit holds, Retry-After), so the button counts that wait down.
// The end time is kept per kind and email in this browser, so a reload doesn't
// reset it. Storage is optional: without it the countdown lasts until a reload.

export type CooldownKind = "reset" | "verify";
type CooldownStorage = Pick<Storage, "getItem" | "setItem" | "removeItem">;

const PREFIX = "trace:mail-cooldown";
/** A saved end time further away than this is ignored (a changed clock, or an edited value). */
const MAX_COOLDOWN_MS = 60 * 60 * 1000;

/**
 * The storage key for one kind and email. The email is hashed (FNV-1a): the key
 * shows which forms waited, not which address was typed.
 */
export function cooldownKey(kind: CooldownKind, email: string): string | null {
  const normalized = email.trim().toLowerCase();
  if (!normalized) return null;
  let hash = 0x811c9dc5;
  for (let i = 0; i < normalized.length; i++) {
    hash ^= normalized.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return `${PREFIX}:${kind}:${hash.toString(16)}`;
}

/** Whole seconds until `endsAt`, rounded up; 0 once it has passed or when there is none. */
export function secondsLeft(endsAt: number | null, now: number): number {
  return endsAt === null ? 0 : Math.max(0, Math.ceil((endsAt - now) / 1000));
}

/** How long until the next whole second of the countdown, so the label changes on time. */
export function nextTickMs(endsAt: number, now: number): number {
  const left = endsAt - now;
  if (left <= 0) return 0;
  return left % 1000 || 1000;
}

/** The button's countdown: 59 is "0:59", 900 is "15:00". */
export function formatCountdown(seconds: number): string {
  const s = Math.max(0, Math.ceil(seconds));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
}

/** What a screen reader hears once when the wait starts: whole minutes, rounded up. */
export function cooldownAnnouncement(seconds: number): string {
  const minutes = Math.max(1, Math.ceil(seconds / 60));
  return `You can send another in ${minutes} ${minutes === 1 ? "minute" : "minutes"}.`;
}

export const COOLDOWN_OVER_ANNOUNCEMENT = "You can send another email now.";

/** The wait to count down after a 429: its Retry-After, or the usual gap when it has none. */
export function cooldownFromRetryAfter(retryAfterSeconds: number | null): number {
  return retryAfterSeconds && retryAfterSeconds > 0 ? retryAfterSeconds : RESEND_COOLDOWN_SECONDS;
}

/** This browser's localStorage, or undefined when it's blocked (private mode, a sandbox). */
export function browserStorage(): CooldownStorage | undefined {
  try {
    return typeof window === "undefined" ? undefined : window.localStorage;
  } catch {
    return undefined;
  }
}

/** The saved end time for `key` while it's still ahead (within an hour), else null; a passed or odd one is removed. */
export function readCooldownEnd(key: string, now: number, storage: CooldownStorage | undefined = browserStorage()): number | null {
  if (!storage) return null;
  try {
    const raw = storage.getItem(key);
    if (raw === null) return null;
    const endsAt = Number(raw);
    if (Number.isFinite(endsAt) && endsAt > now && endsAt - now <= MAX_COOLDOWN_MS) return endsAt;
    storage.removeItem(key);
  } catch {
    // Storage can throw (blocked, full): the countdown still works for this page.
  }
  return null;
}

/** Saves the end time for `key`. Never throws. */
export function saveCooldownEnd(key: string, endsAt: number, storage: CooldownStorage | undefined = browserStorage()): void {
  try {
    storage?.setItem(key, String(endsAt));
  } catch {
    // As above: nothing to do without storage.
  }
}
