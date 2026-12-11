import type { Bindings } from "../../env";
import { countHit } from "../rate-limit";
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
 * inbox being flooded from many addresses. 15 minutes, the longest window
 * Better Auth knows, so its pruning of rate_limit rows never resets this early.
 */
export const MAIL_CAP = { max: 3, windowMs: 15 * 60 * 1000 } as const;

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

/** Sends one email unless mail isn't set up or the person's cap is reached. Never throws. */
export async function deliverMail(env: Bindings, kind: MailKind, to: Recipient, content: MailContent, send: Send = sendMail): Promise<MailOutcome> {
  if (!mailConfigured(env)) {
    // Before the owner adds the Gmail secrets: the flows still answer normally, nothing is sent.
    log("warn", "mail.not_configured", { kind });
    return "not_configured";
  }
  try {
    const hit = await countHit(env.DB, `mail:${kind}:${to.id}`, MAIL_CAP.windowMs);
    if (hit && hit.count > MAIL_CAP.max) {
      log("warn", "mail.capped", { kind });
      return "capped";
    }
  } catch (error) {
    // A counter fault must not stop someone getting back into their account.
    log("warn", "rate_limit.failed", { bucket: `mail_${kind}`, error: error instanceof Error ? error.name : "unknown" });
  }
  try {
    await send(env, { to: to.email, ...content });
    log("info", "mail.sent", { kind });
    return "sent";
  } catch (error) {
    const errorClass = mailErrorClass(error);
    log("error", "mail.failed", { kind, errorClass });
    // A new error with the class only: the original message can quote the server's reply, address included.
    createReporter(env, runInBackground).captureError(new Error(`Mail failed: ${errorClass}`), { route: "mail", tags: { kind, errorClass } });
    return "failed";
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
