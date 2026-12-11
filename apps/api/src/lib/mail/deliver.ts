import { RESEND_COOLDOWN_SECONDS } from "@trace/shared";
import type { Bindings } from "../../env";
import { countHit, takeDailySlot } from "../rate-limit";
import { log } from "../telemetry/log";
import { createReporter } from "../telemetry/reporter";
import { runInBackground } from "../telemetry/request-context";
import type { MailContent } from "./templates";
import { type MailMessage, mailConfigured, sendMail } from "./transport";

// Sends account email in the background and logs what happened (ADR 0034).
// Logs carry the kind and an error class only: never the address, the link or
// the token (docs/guidelines/coding.md, "Never log or send").

export type MailKind = "reset" | "verify";
export type MailOutcome = "sent" | "failed" | "not_configured" | "capped";

/**
 * Per person and kind, on top of Better Auth's per-address limits: stops one
 * inbox being flooded from many addresses. 15 minutes, within Better Auth's
 * longest rule window (1 hour, sign-up), so its pruning of rate_limit rows
 * never resets this early.
 */
export const MAIL_CAP = { max: 3, windowMs: 15 * 60 * 1000 } as const;

/**
 * Per person and kind: at most one mail a minute (RESEND_COOLDOWN_SECONDS, the
 * forms count the same gap down). A second ask inside it sends nothing and
 * doesn't count against MAIL_CAP. A fixed window that only a send can start,
 * so two sent mails are always at least this far apart. 1 minute, well within
 * Better Auth's pruning window (1 hour).
 */
export const MAIL_COOLDOWN_MS = RESEND_COOLDOWN_SECONDS * 1000;

/**
 * For all of Trace per UTC day (ADR 0034): Gmail allows about 500 a day, so sign-up floods from many addresses stop
 * well before it. Verify and reset mails share one counter; verify mails stop at 300 so 100 stay for password
 * resets, which get someone back into their account.
 */
export const MAIL_DAY_CAP = { key: "mail:day", verify: 300, reset: 400 } as const;

/** One send never holds the Worker longer than this (the transport has its own 10 s socket timeouts per step). */
export const MAIL_DEADLINE_MS = 20_000;

type Recipient = { id: string; email: string };
type Send = (env: Bindings, message: MailMessage) => Promise<void>;

/**
 * Starts sending without holding the request (waitUntil), so a reset or
 * sign-up answers as fast whether or not mail goes out: the response never
 * tells anyone whether the address has an account.
 */
export function queueMail(env: Bindings, kind: MailKind, to: Recipient, content: MailContent): void {
  runInBackground(deliverMail(env, kind, to, content));
}

/**
 * Sends one email unless mail isn't set up, the person asked within the last minute, or a cap (the person's, or
 * Trace's for the day) is reached. Never throws.
 */
export async function deliverMail(env: Bindings, kind: MailKind, to: Recipient, content: MailContent, send: Send = sendMail): Promise<MailOutcome> {
  if (!mailConfigured(env)) {
    // Before the owner adds the Gmail secrets: the flows still answer normally, nothing is sent.
    log("warn", "mail.not_configured", { kind });
    return "not_configured";
  }
  const scope = await capScope(env, kind, to.id);
  if (scope) {
    log("warn", "mail.capped", { kind, scope });
    return "capped";
  }
  try {
    await withDeadline(send(env, { to: to.email, ...content }), MAIL_DEADLINE_MS);
    log("info", "mail.sent", { kind });
    return "sent";
  } catch (error) {
    const errorClass = mailErrorClass(error);
    // A timeout is an unknown outcome: the server may have taken the message before the deadline. Nothing retries a
    // send, so the worst case is the person asking again and getting two mails (ADR 0034).
    log("error", "mail.failed", { kind, errorClass, outcome: errorClass === "timeout" ? "unknown" : "not_sent" });
    // A new error with the class only: the original message can quote the server's reply, address included.
    createReporter(env, runInBackground).captureError(new Error(`Mail failed: ${errorClass}`), { route: "mail", tags: { kind, errorClass } });
    return "failed";
  }
}

/**
 * Which limit stops this mail: the minimum gap (`cooldown`), the person's cap (`person`), Trace's for the day (`day`),
 * or none (null).
 */
async function capScope(env: Bindings, kind: MailKind, userId: string): Promise<"cooldown" | "person" | "day" | null> {
  try {
    const gap = await countHit(env.DB, mailCooldownKey(kind, userId), MAIL_COOLDOWN_MS);
    // A second ask inside the gap takes nothing from the person's cap or the day's.
    if (gap && gap.count > 1) return "cooldown";
    const hit = await countHit(env.DB, `mail:${kind}:${userId}`, MAIL_CAP.windowMs);
    if (hit && hit.count > MAIL_CAP.max) return "person";
    // Only a mail that passed the person's cap takes a slot of the day.
    if ((await takeDailySlot(env.DB, MAIL_DAY_CAP.key, MAIL_DAY_CAP[kind])) === null) return "day";
  } catch (error) {
    // A counter fault must not stop someone getting back into their account.
    log("warn", "rate_limit.failed", { bucket: `mail_${kind}`, error: error instanceof Error ? error.name : "unknown" });
  }
  return null;
}

/** The rate_limit key of the minimum gap between two mails of one kind for one person. */
function mailCooldownKey(kind: MailKind, userId: string): string {
  return `mail:${kind}:cooldown:${userId}`;
}

/** Rejects with a "timeout" error (mailErrorClass: timeout) when `work` takes longer than `ms`. */
async function withDeadline<T>(work: Promise<T>, ms: number): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const deadline = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error(`Mail send timeout after ${ms} ms`)), ms);
  });
  try {
    return await Promise.race([work, deadline]);
  } finally {
    if (timer !== undefined) clearTimeout(timer);
  }
}

/**
 * A short, address-free label for why sending failed, for logs and alerts:
 * timeout, auth (wrong app password, or 2-step verification off), connect,
 * rejected (the server refused the sender or recipient, or the daily limit), or other.
 */
export function mailErrorClass(error: unknown): string {
  const message = error instanceof Error ? error.message : "";
  if (/timeout/i.test(message)) return "timeout";
  if (/auth|login|\b53[45]\b/i.test(message)) return "auth";
  if (/connect|socket|closed/i.test(message)) return "connect";
  if (/rcpt|mail from|\b55\d\b|\b45\d\b/i.test(message)) return "rejected";
  return "other";
}
