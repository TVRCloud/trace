// The two emails Trace sends (ADR 0034): plain text plus the same words as
// simple HTML. No images, no tracking, no remote content. Copy follows
// docs/guidelines/design.md (plain, short, second person).

/** What a template builds; the transport adds the recipient. */
export type MailContent = { subject: string; text: string; html: string };

/** Reset links work for an hour (Better Auth's resetPasswordTokenExpiresIn). */
export const RESET_LINK_SECONDS = 60 * 60;
/** Verification links work for a day: people often open them later. */
export const VERIFY_LINK_SECONDS = 24 * 60 * 60;

/** The web page that asks for the new password; the token rides in the query string. */
export function resetPasswordLink(appUrl: string, token: string): string {
  return `${trimSlash(appUrl)}/reset-password?token=${encodeURIComponent(token)}`;
}

/**
 * Better Auth's verify endpoint on the app origin (the app Worker forwards /api):
 * it marks the email verified, then sends the browser to the web /verify-email
 * page, with `?error=` when the link is bad or old.
 */
export function verifyEmailLink(appUrl: string, token: string): string {
  return `${trimSlash(appUrl)}/api/auth/verify-email?token=${encodeURIComponent(token)}&callbackURL=${encodeURIComponent("/verify-email")}`;
}

export function resetPasswordEmail(url: string): MailContent {
  return build("Reset your Trace password", [
    "Use this link to choose a new password for your Trace account:",
    { url, label: "Choose a new password" },
    "The link works for 1 hour, and only once. Choosing a new password signs you out on every device.",
    "If you didn't ask for this, ignore this email. Your password stays the same.",
  ]);
}

export function verifyEmailEmail(url: string): MailContent {
  return build("Verify your email for Trace", [
    "Confirm this is your email address, so you can always get back into your Trace account:",
    { url, label: "Verify my email" },
    "The link works for 24 hours.",
    "If you didn't ask for this, ignore this email.",
  ]);
}

type Block = string | { url: string; label: string };

function build(subject: string, blocks: Block[]): MailContent {
  const text = blocks.map((b) => (typeof b === "string" ? b : b.url)).join("\n\n");
  const body = blocks
    .map((b) =>
      typeof b === "string"
        ? `<p>${escapeHtml(b)}</p>`
        : `<p><a href="${escapeHtml(b.url)}">${escapeHtml(b.label)}</a></p><p>Or paste this into your browser:<br>${escapeHtml(b.url)}</p>`,
    )
    .join("\n");
  const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${escapeHtml(subject)}</title></head>
<body style="font-family: system-ui, -apple-system, 'Segoe UI', sans-serif; line-height: 1.5; max-width: 36em; margin: 0 auto; padding: 1em;">
${body}
<p>Trace</p>
</body></html>`;
  return { subject, text: `${text}\n\nTrace\n`, html };
}

function trimSlash(url: string): string {
  return url.replace(/\/+$/, "");
}

function escapeHtml(value: string): string {
  return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
