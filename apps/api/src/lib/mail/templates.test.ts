import { describe, expect, it } from "vitest";
import { resetPasswordEmail, resetPasswordLink, verifyEmailEmail, verifyEmailLink } from "./templates";

const APP = "https://app.example.com/";
const TO = "person@example.com";

describe("mail links", () => {
  it("sends a reset to the web page with the token in the query", () => {
    expect(resetPasswordLink(APP, "abc123")).toBe("https://app.example.com/reset-password?token=abc123");
  });

  it("sends verification through Better Auth, landing on /verify-email", () => {
    expect(verifyEmailLink(APP, "a.b-c_d")).toBe(
      "https://app.example.com/api/auth/verify-email?token=a.b-c_d&callbackURL=%2Fverify-email",
    );
  });

  it("encodes anything odd in a token", () => {
    expect(resetPasswordLink(APP, "a b&c")).toContain("token=a%20b%26c");
  });
});

const both = () => [
  { kind: "reset", url: resetPasswordLink(APP, "tok"), mail: resetPasswordEmail(resetPasswordLink(APP, "tok"), TO) },
  { kind: "verify", url: verifyEmailLink(APP, "tok"), mail: verifyEmailEmail(verifyEmailLink(APP, "tok"), TO) },
];

/** The text outside every <!-- ... --> comment, cut by position so nothing left over can form a new one. */
function withoutComments(html: string): string {
  let out = "";
  let at = 0;
  for (let open = html.indexOf("<!--"); open !== -1; open = html.indexOf("<!--", at)) {
    out += html.slice(at, open);
    const close = html.indexOf("-->", open + 4);
    if (close === -1) return out;
    at = close + 3;
  }
  return out + html.slice(at);
}

/** The visible text of the HTML part, tags and the hidden preheader removed, entities decoded. */
function visibleText(html: string): string {
  const body = withoutComments(html.replace(/<head>[\s\S]*<\/head>/, "").replace(/<div style="display:none[\s\S]*?<\/div>/, ""));
  return body
    .replace(/<[^>]+>/g, " ")
    .replace(/&#39;/g, "'")
    .replace(/&amp;/g, "&")
    .replace(/\s+/g, " ");
}

describe("mail templates", () => {
  it("builds the reset email: subject, expiry, single use, ignore line", () => {
    const mail = resetPasswordEmail(resetPasswordLink(APP, "tok"), TO);
    expect(mail.subject).toBe("Reset your Trace password");
    for (const part of [mail.text, visibleText(mail.html)]) {
      expect(part).toContain("1 hour");
      expect(part).toContain("only once");
      expect(part).toContain("If you didn't ask for this, you can ignore this email. Your password stays the same.");
    }
  });

  it("builds the verification email: subject, expiry, why it matters", () => {
    const mail = verifyEmailEmail(verifyEmailLink(APP, "tok"), TO);
    expect(mail.subject).toBe("Verify your email for Trace");
    for (const part of [mail.text, visibleText(mail.html)]) {
      expect(part).toContain("24 hours");
      expect(part).toContain("password reset links");
    }
    // & in the link is escaped inside the HTML.
    expect(mail.html).toContain("token=tok&amp;callbackURL=%2Fverify-email");
  });

  it.each(both())("$kind: the button and the paste-this link both go to the action link", ({ url, mail }) => {
    const href = url.replace(/&/g, "&amp;");
    expect(mail.html).toMatch(new RegExp(`<a class="btn" href="${escapeRegExp(href)}"`));
    expect(mail.html).toContain("Button not working? Paste this link into your browser:");
    expect(mail.html).toContain(`>${href}</a>`);
    expect(mail.html).toContain("word-break:break-all");
  });

  it.each(both())("$kind: has a hidden preheader, a title, lang and dark mode", ({ mail }) => {
    expect(mail.html).toMatch(/<div style="display:none;[^"]*mso-hide:all;[^"]*">[^<&]+\./);
    expect(mail.html).toContain(`<title>${mail.subject}</title>`);
    expect(mail.html).toContain('<html lang="en" dir="ltr"');
    expect(mail.html).toContain('<meta name="color-scheme" content="light dark">');
    expect(mail.html).toContain("@media (prefers-color-scheme:dark)");
    expect(mail.html).toContain("[data-ogsc]");
    expect(mail.html).toContain('role="presentation"');
  });

  it.each(both())("$kind: no images, scripts, fonts or remote content beyond the link and the app", ({ mail }) => {
    expect(mail.html).not.toMatch(/<img|<script|<link|<svg|<iframe|src=|url\(|@import|@font-face/i);
    const urls = new Set(mail.html.match(/https?:\/\/[^"'<\s]+/g));
    // The XML namespaces Outlook needs are names, never fetched.
    for (const u of urls) {
      if (u.startsWith("http://www.w3.org/") || u.startsWith("urn:")) continue;
      expect(new URL(u).origin).toBe("https://app.example.com");
    }
  });

  it.each(both())("$kind: the footer names the address and the app", ({ mail }) => {
    expect(visibleText(mail.html)).toContain(`We sent this to ${TO}`);
    expect(mail.text).toContain(`We sent this to ${TO}`);
    expect(mail.text).toContain("Trace, https://app.example.com");
    expect(mail.html).toContain('href="https://app.example.com"');
  });

  it.each(both())("$kind: the text part says what the HTML says", ({ url, mail }) => {
    const html = visibleText(mail.html);
    const lines = mail.text.split("\n").filter((l) => l !== "" && l !== "--" && !l.endsWith(":") && l !== url && !l.startsWith("Trace, "));
    for (const line of lines) expect(html).toContain(line);
    expect(mail.text).toContain(`\n${url}\n`);
    expect(mail.text).not.toMatch(/<[a-z]/i);
  });

  it.each(both())("$kind: stays small and has no exclamation marks", ({ mail }) => {
    expect(new TextEncoder().encode(mail.html).length).toBeLessThan(20 * 1024);
    expect(visibleText(mail.html)).not.toContain("!");
    expect(mail.text).not.toContain("!");
  });

  it("escapes HTML in the link and the address", () => {
    const mail = resetPasswordEmail('https://x.test/"><script>', '"><b>x</b>@example.com');
    expect(mail.html).not.toContain("<script>");
    expect(mail.html).not.toContain("<b>x</b>");
    expect(mail.html).toContain("&quot;&gt;&lt;b&gt;x&lt;/b&gt;@example.com");
  });

  it("refuses links that aren't https, except http to localhost for development", () => {
    expect(() => resetPasswordEmail("http://app.example.com/reset-password?token=1", TO)).toThrow();
    expect(() => verifyEmailEmail("javascript:alert(1)", TO)).toThrow();
    expect(resetPasswordEmail("http://localhost:5173/reset-password?token=1", TO).html).toContain("http://localhost:5173/reset-password?token=1");
  });
});

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}
