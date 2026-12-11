import { describe, expect, it } from "vitest";
import { resetPasswordEmail, resetPasswordLink, verifyEmailEmail, verifyEmailLink } from "./templates";

const APP = "https://app.example.com/";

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

describe("mail templates", () => {
  it("builds the reset email: subject, link in text and HTML, expiry, ignore line", () => {
    const url = resetPasswordLink(APP, "tok");
    const mail = resetPasswordEmail(url);
    expect(mail.subject).toBe("Reset your Trace password");
    expect(mail.text).toContain(url);
    expect(mail.text).toContain("1 hour");
    expect(mail.text).toContain("If you didn't ask for this, ignore this email.");
    expect(mail.html).toContain(`href="${url}"`);
  });

  it("builds the verification email", () => {
    const url = verifyEmailLink(APP, "tok");
    const mail = verifyEmailEmail(url);
    expect(mail.subject).toBe("Verify your email for Trace");
    expect(mail.text).toContain(url);
    expect(mail.text).toContain("24 hours");
    // & in the link is escaped inside the HTML attribute.
    expect(mail.html).toContain("token=tok&amp;callbackURL=%2Fverify-email");
  });

  it("has no images, scripts or remote content", () => {
    for (const mail of [resetPasswordEmail("https://x.test/r?token=1"), verifyEmailEmail("https://x.test/v?token=1")]) {
      expect(mail.html).not.toMatch(/<img|<script|<link|src=|url\(/i);
    }
  });

  it("escapes HTML in a link", () => {
    expect(resetPasswordEmail('https://x.test/"><script>').html).not.toContain("<script>");
  });
});
