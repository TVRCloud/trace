import type { Bindings } from "../../env";

// The one file that knows how mail leaves Trace (ADR 0034). Today: Gmail over
// SMTP with an app password, through Workers TCP sockets, using worker-mailer.
// Port 465 with TLS from the first byte, not 587 with STARTTLS: worker-mailer
// carries on in plain text when a server doesn't offer STARTTLS, so anyone in
// the path who strips that offer would read the app password. Moving to an HTTP provider (Resend, Cloudflare Email)
// means rewriting this file only; callers use `sendMail` and `mailConfigured`.

/** One message. Plain text always; the HTML is the same words, simply laid out. */
export type MailMessage = { to: string; subject: string; text: string; html: string };

type MailEnv = Pick<Bindings, "GMAIL_USER" | "GMAIL_APP_PASSWORD" | "MAIL_FROM_NAME">;

const SMTP_HOST = "smtp.gmail.com";
const SMTP_PORT = 465;
/** Gmail answers in well under a second; give up long before the Worker would. */
const TIMEOUT_MS = 10_000;

/** True when the sender's address and app password are both set. */
export function mailConfigured(env: MailEnv): boolean {
  return !!env.GMAIL_USER?.trim() && !!env.GMAIL_APP_PASSWORD?.trim();
}

/**
 * Sends one message, or throws. Call only when `mailConfigured(env)` is true.
 * worker-mailer is loaded on first use: it imports cloudflare:sockets, which
 * only the Workers runtime has, and most requests never send mail.
 */
export async function sendMail(env: MailEnv, message: MailMessage): Promise<void> {
  const user = env.GMAIL_USER?.trim() ?? "";
  // Google shows app passwords in groups of four; the spaces aren't part of it.
  const password = env.GMAIL_APP_PASSWORD?.replace(/\s+/g, "") ?? "";
  const { WorkerMailer, LogLevel } = await import("worker-mailer");
  await WorkerMailer.send(
    {
      host: SMTP_HOST,
      port: SMTP_PORT,
      secure: true,
      credentials: { username: user, password },
      authType: ["plain", "login"],
      // Its own log lines would carry server replies, which can quote the recipient's address.
      logLevel: LogLevel.NONE,
      socketTimeoutMs: TIMEOUT_MS,
      responseTimeoutMs: TIMEOUT_MS,
    },
    {
      from: { name: env.MAIL_FROM_NAME?.trim() || "Trace", email: user },
      to: message.to,
      subject: message.subject,
      text: message.text,
      html: message.html,
    },
  );
}
