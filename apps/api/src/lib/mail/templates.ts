import { brandGradient, colors, radii } from "@trace/ui-tokens";

// The two emails Trace sends (ADR 0034): a plain-text part plus HTML built for
// email clients, not browsers. Table layout, every style that matters inline
// (Gmail can drop <style>), a <style> block only for dark mode and small
// screens, system fonts, no images, no remote content, no tracking. Copy
// follows docs/guidelines/design.md (plain, short, second person, sentence case).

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

/** `url`: the reset link; `to`: the address it goes to (shown in the footer). */
export function resetPasswordEmail(url: string, to: string): MailContent {
  return build({
    subject: "Reset your Trace password",
    preheader: "Choose a new password. The link works for 1 hour.",
    heading: "Reset your password",
    intro: "Someone asked to reset the password for your Trace account. If that was you, choose a new one.",
    action: { url, label: "Choose a new password" },
    notes: [
      "The link works for 1 hour, and only once. A new password signs you out on every device.",
      "If you didn't ask for this, you can ignore this email. Your password stays the same.",
    ],
    reason: "because someone asked to reset the password for this address on Trace",
    to,
  });
}

/** `url`: the verification link; `to`: the address being verified (shown in the footer). */
export function verifyEmailEmail(url: string, to: string): MailContent {
  return build({
    subject: "Verify your email for Trace",
    preheader: "Confirm this address for your Trace account. The link works for 24 hours.",
    heading: "Verify your email",
    intro: "Confirm that this address is yours. Trace sends password reset links here, so it's how you get back into your account if you forget your password.",
    action: { url, label: "Verify email address" },
    notes: ["The link works for 24 hours.", "If you didn't sign up for Trace, you can ignore this email. Nothing changes unless the link is used."],
    reason: "because it was added to a Trace account",
    to,
  });
}

type Spec = {
  subject: string;
  /** The inbox preview line, hidden in the body. */
  preheader: string;
  heading: string;
  intro: string;
  action: { url: string; label: string };
  notes: string[];
  /** Finishes "We sent this to <address> …". */
  reason: string;
  to: string;
};

const L = colors.light;
const D = colors.dark;
/** The flat graphite of the brand tile (BrandMark), the same in both themes. */
const TILE = brandGradient[0];
const FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif";

// Dark mode and small screens only: the inline light version stands alone where
// a client drops this block. [data-ogsc]/[data-ogsb] are Outlook.com's dark mode.
const STYLE = `
:root{color-scheme:light dark;supported-color-schemes:light dark}
body{margin:0;padding:0;-webkit-text-size-adjust:100%;text-size-adjust:100%}
a.link{word-break:break-all}
@media (max-width:600px){.outer{padding:24px 12px!important}.pad{padding:28px 22px!important}.h1{font-size:22px!important;line-height:28px!important}}
@media (prefers-color-scheme:dark){
.bg{background:${D.bg}!important}
.card{background:${D.card}!important;border-color:${D.card2}!important}
.rule{border-color:${D.card2}!important}
.ink{color:${D.ink}!important}
.ink2{color:${D.ink2}!important}
.link{color:${D.link}!important}
.btn{background:${D.primary}!important;color:${D.onPrimary}!important}
.tile{border-color:${D.card2}!important}
}
[data-ogsb] .bg{background:${D.bg}!important}
[data-ogsb] .card{background:${D.card}!important;border-color:${D.card2}!important}
[data-ogsb] .btn{background:${D.primary}!important}
[data-ogsc] .ink{color:${D.ink}!important}
[data-ogsc] .ink2{color:${D.ink2}!important}
[data-ogsc] .link{color:${D.link}!important}
[data-ogsc] .btn{color:${D.onPrimary}!important}`;

// Zero-width filler after the preheader, so the inbox preview doesn't pull in the body text.
const PREHEADER_PAD = "&#847;&zwnj;&nbsp;".repeat(60);

function build(spec: Spec): MailContent {
  const link = checkLink(spec.action.url);
  const app = new URL(link).origin;
  const e = {
    subject: escapeHtml(spec.subject),
    url: escapeHtml(link),
    app: escapeHtml(app),
    appHost: escapeHtml(new URL(link).host),
    to: escapeHtml(spec.to),
  };
  const p = (text: string, extra = "") =>
    `<p class="ink2" style="margin:0 0 12px;font-size:14px;line-height:21px;color:${L.ink2};${extra}">${escapeHtml(text)}</p>`;

  const html = `<!doctype html>
<html lang="en" dir="ltr" xmlns="http://www.w3.org/1999/xhtml" xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="X-UA-Compatible" content="IE=edge">
<meta name="x-apple-disable-message-reformatting">
<meta name="format-detection" content="telephone=no, date=no, address=no, email=no, url=no">
<meta name="color-scheme" content="light dark">
<meta name="supported-color-schemes" content="light dark">
<title>${e.subject}</title>
<!--[if mso]><noscript><xml><o:OfficeDocumentSettings><o:PixelsPerInch>96</o:PixelsPerInch></o:OfficeDocumentSettings></xml></noscript><![endif]-->
<style>${STYLE}
</style>
</head>
<body class="bg" style="margin:0;padding:0;background:${L.bg};">
<div style="display:none;max-height:0;max-width:0;overflow:hidden;opacity:0;mso-hide:all;font-size:1px;line-height:1px;color:${L.bg};">${escapeHtml(spec.preheader)}${PREHEADER_PAD}</div>
<table role="presentation" class="bg" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:${L.bg};">
<tr><td class="outer" align="center" style="padding:40px 16px;">
<!--[if mso]><table role="presentation" width="560" cellpadding="0" cellspacing="0" border="0"><tr><td><![endif]-->
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;font-family:${FONT};">
<tr><td style="padding:0 4px 20px;">
<table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr>
<td class="tile" width="28" height="28" align="center" valign="middle" bgcolor="${TILE}" style="width:28px;height:28px;background:${TILE};border:1px solid ${TILE};border-radius:8px;">
<table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr><td width="8" height="8" bgcolor="${L.hero}" style="width:8px;height:8px;background:${L.hero};border-radius:4px;font-size:0;line-height:0;">&nbsp;</td></tr></table>
</td>
<td class="ink" style="padding-left:10px;font-size:19px;line-height:28px;font-weight:700;letter-spacing:-0.2px;color:${L.ink};">Trace</td>
</tr></table>
</td></tr>
<tr><td class="card pad" bgcolor="${L.card}" style="padding:40px;background:${L.card};border:1px solid ${L.line2};border-radius:${radii.md}px;">
<h1 class="ink h1" style="margin:0 0 12px;font-size:24px;line-height:30px;font-weight:600;color:${L.ink};">${escapeHtml(spec.heading)}</h1>
<p class="ink" style="margin:0 0 28px;font-size:16px;line-height:24px;color:${L.ink};">${escapeHtml(spec.intro)}</p>
<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 28px;"><tr><td>
<a class="btn" href="${e.url}" target="_blank" style="display:inline-block;background:${L.primary};color:${L.onPrimary};font-size:16px;line-height:20px;font-weight:600;text-decoration:none;padding:14px 26px;border-radius:${radii.sm}px;mso-padding-alt:0;"><!--[if mso]><i style="mso-font-width:150%;mso-text-raise:28px" hidden>&emsp;&emsp;</i><![endif]--><span style="mso-text-raise:14px;">${escapeHtml(spec.action.label)}</span><!--[if mso]><i style="mso-font-width:150%" hidden>&emsp;&emsp;&#8203;</i><![endif]--></a>
</td></tr></table>
${spec.notes.map((n) => p(n)).join("\n")}
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin-top:16px;"><tr><td class="rule" style="padding-top:20px;border-top:1px solid ${L.line2};">
${p("Button not working? Paste this link into your browser:", "margin-bottom:6px;")}
<p style="margin:0;font-size:13px;line-height:19px;word-break:break-all;overflow-wrap:anywhere;"><a class="link" href="${e.url}" target="_blank" style="color:${L.link};text-decoration:underline;word-break:break-all;">${e.url}</a></p>
</td></tr></table>
</td></tr>
<tr><td style="padding:20px 4px 0;">
<p class="ink2" style="margin:0 0 6px;font-size:13px;line-height:19px;color:${L.ink2};">We sent this to <span class="ink" style="color:${L.ink};">${e.to}</span> ${escapeHtml(spec.reason)}. Trace only emails you about your account.</p>
<p class="ink2" style="margin:0;font-size:13px;line-height:19px;color:${L.ink2};">Trace, <a class="ink2" href="${e.app}" target="_blank" style="color:${L.ink2};text-decoration:underline;">${e.appHost}</a></p>
</td></tr>
</table>
<!--[if mso]></td></tr></table><![endif]-->
</td></tr>
</table>
</body>
</html>`;

  const text = [
    spec.heading,
    "",
    spec.intro,
    "",
    `${spec.action.label}:`,
    link,
    "",
    ...spec.notes.flatMap((n) => [n, ""]),
    "--",
    `We sent this to ${spec.to} ${spec.reason}. Trace only emails you about your account.`,
    `Trace, ${app}`,
    "",
  ].join("\n");

  return { subject: spec.subject, text, html };
}

/** Only https links, or http to this machine for local development; anything else is a config bug. */
function checkLink(url: string): string {
  const parsed = new URL(url);
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(parsed.hostname);
  if (parsed.protocol === "https:" || (parsed.protocol === "http:" && local)) return url;
  throw new Error("Mail links must be https");
}

function trimSlash(url: string): string {
  return url.replace(/\/+$/, "");
}

function escapeHtml(value: string): string {
  return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
