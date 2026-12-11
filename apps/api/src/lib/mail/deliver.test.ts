import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { Bindings } from "../../env";
import { MAIL_CAP, deliverMail, mailErrorClass } from "./deliver";

const countHit = vi.fn<(...args: unknown[]) => Promise<{ count: number; lastRequest: number } | undefined>>();
vi.mock("../rate-limit", () => ({ countHit: (...args: unknown[]) => countHit(...args) }));

const EMAIL = "person@example.com";
const TOKEN = "secret-token-123";
const content = { subject: "Reset your Trace password", text: `https://app.test/reset-password?token=${TOKEN}`, html: TOKEN };
const configured = { DB: {}, GMAIL_USER: "trace@gmail.com", GMAIL_APP_PASSWORD: "app-password" } as unknown as Bindings;

let lines: string[];
beforeEach(() => {
  lines = [];
  for (const level of ["log", "warn", "error"] as const) {
    vi.spyOn(console, level).mockImplementation((...args: unknown[]) => void lines.push(args.map(String).join(" ")));
  }
  countHit.mockResolvedValue({ count: 1, lastRequest: Date.now() });
});
afterEach(() => vi.restoreAllMocks());

const events = () => lines.map((l) => JSON.parse(l) as Record<string, unknown>);
const noSecretsLogged = () => {
  for (const line of lines) {
    expect(line).not.toContain(EMAIL);
    expect(line).not.toContain(TOKEN);
    expect(line).not.toContain("reset-password");
  }
};

describe("deliverMail", () => {
  it("sends nothing and warns when Gmail isn't set up", async () => {
    const send = vi.fn();
    const outcome = await deliverMail({ DB: {} } as unknown as Bindings, "reset", { id: "u1", email: EMAIL }, content, send);
    expect(outcome).toBe("not_configured");
    expect(send).not.toHaveBeenCalled();
    expect(events()).toEqual([expect.objectContaining({ level: "warn", event: "mail.not_configured", kind: "reset" })]);
    noSecretsLogged();
  });

  it("sends once to the person and logs the kind only", async () => {
    const send = vi.fn(async () => {});
    expect(await deliverMail(configured, "verify", { id: "u1", email: EMAIL }, content, send)).toBe("sent");
    expect(send).toHaveBeenCalledExactlyOnceWith(configured, { to: EMAIL, ...content });
    expect(countHit).toHaveBeenCalledWith(configured.DB, "mail:verify:u1", MAIL_CAP.windowMs);
    expect(events()).toEqual([expect.objectContaining({ level: "info", event: "mail.sent", kind: "verify" })]);
    noSecretsLogged();
  });

  it("stops at the per-person cap", async () => {
    countHit.mockResolvedValue({ count: MAIL_CAP.max + 1, lastRequest: Date.now() });
    const send = vi.fn();
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("capped");
    expect(send).not.toHaveBeenCalled();
    expect(events()[0]).toMatchObject({ event: "mail.capped", kind: "reset" });
  });

  it("still sends when the counter fails", async () => {
    countHit.mockRejectedValue(new Error("D1 down"));
    const send = vi.fn(async () => {});
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("sent");
  });

  it("logs a failure with its class, never the server's words (which can quote the address)", async () => {
    const send = vi.fn(async () => {
      throw new Error(`Invalid RCPT TO: <${EMAIL}> 550 no such user`);
    });
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("failed");
    expect(events()).toEqual([expect.objectContaining({ level: "error", event: "mail.failed", kind: "reset", errorClass: "rejected" })]);
    noSecretsLogged();
  });
});

describe("mailErrorClass", () => {
  it.each([
    ["Timeout while waiting for smtp server response", "timeout"],
    ["Failed to plain authentication: 535 5.7.8 Username and Password not accepted", "auth"],
    ["SMTP connection closed by server", "connect"],
    ["Invalid MAIL FROM: <a@b> 550", "rejected"],
    ["something else", "other"],
  ])("%s → %s", (message, expected) => {
    expect(mailErrorClass(new Error(message))).toBe(expected);
  });

  it("handles a thrown non-error", () => {
    expect(mailErrorClass("nope")).toBe("other");
  });
});
