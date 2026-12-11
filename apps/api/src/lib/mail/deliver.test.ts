import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { Bindings } from "../../env";
import { MAIL_CAP, MAIL_COOLDOWN_MS, MAIL_DAY_CAP, MAIL_DEADLINE_MS, deliverMail, mailErrorClass } from "./deliver";

const countHit = vi.fn<(...args: unknown[]) => Promise<{ count: number; lastRequest: number } | undefined>>();
const takeDailySlot = vi.fn<(...args: unknown[]) => Promise<number | null>>();
vi.mock("../rate-limit", () => ({ countHit: (...args: unknown[]) => countHit(...args), takeDailySlot: (...args: unknown[]) => takeDailySlot(...args) }));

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
  countHit.mockReset();
  countHit.mockResolvedValue({ count: 1, lastRequest: Date.now() });
  takeDailySlot.mockResolvedValue(1);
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
    expect(countHit).toHaveBeenCalledWith(configured.DB, "mail:verify:cooldown:u1", MAIL_COOLDOWN_MS);
    expect(countHit).toHaveBeenCalledWith(configured.DB, "mail:verify:u1", MAIL_CAP.windowMs);
    expect(events()).toEqual([expect.objectContaining({ level: "info", event: "mail.sent", kind: "verify" })]);
    noSecretsLogged();
  });

  it("keeps a 1-minute gap per person and kind: a second ask sends nothing and counts against no other cap", async () => {
    expect(MAIL_COOLDOWN_MS).toBe(60_000);
    countHit.mockImplementation(async (_db, key) => ({ count: key === "mail:reset:cooldown:u1" ? 2 : 1, lastRequest: Date.now() }));
    const send = vi.fn();
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("capped");
    expect(send).not.toHaveBeenCalled();
    expect(countHit).toHaveBeenCalledExactlyOnceWith(configured.DB, "mail:reset:cooldown:u1", MAIL_COOLDOWN_MS);
    expect(takeDailySlot).not.toHaveBeenCalled();
    expect(events()).toEqual([expect.objectContaining({ level: "warn", event: "mail.capped", kind: "reset", scope: "cooldown" })]);
    noSecretsLogged();
  });

  it("keeps the gap per kind: a reset right after a verify mail still goes", async () => {
    countHit.mockImplementation(async (_db, key) => ({ count: key === "mail:verify:cooldown:u1" ? 2 : 1, lastRequest: Date.now() }));
    const send = vi.fn(async () => {});
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("sent");
  });

  it("stops at the per-person cap", async () => {
    countHit.mockImplementation(async (_db, key) => ({ count: key === "mail:reset:u1" ? MAIL_CAP.max + 1 : 1, lastRequest: Date.now() }));
    const send = vi.fn();
    expect(await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send)).toBe("capped");
    expect(send).not.toHaveBeenCalled();
    expect(events()[0]).toMatchObject({ event: "mail.capped", kind: "reset", scope: "person" });
    // A mail the person's cap stops takes no slot of the day.
    expect(takeDailySlot).not.toHaveBeenCalled();
  });

  it("takes a slot of the day: verify mails up to 300, resets up to 400 (a reserve for getting back in)", async () => {
    const send = vi.fn(async () => {});
    await deliverMail(configured, "verify", { id: "u1", email: EMAIL }, content, send);
    expect(takeDailySlot).toHaveBeenLastCalledWith(configured.DB, "mail:day", 300);
    await deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send);
    expect(takeDailySlot).toHaveBeenLastCalledWith(configured.DB, "mail:day", 400);
    expect(MAIL_DAY_CAP).toEqual({ key: "mail:day", verify: 300, reset: 400 });
  });

  it("stops at the day cap and logs the scope", async () => {
    takeDailySlot.mockResolvedValue(null);
    const send = vi.fn();
    expect(await deliverMail(configured, "verify", { id: "u1", email: EMAIL }, content, send)).toBe("capped");
    expect(send).not.toHaveBeenCalled();
    expect(events()).toEqual([expect.objectContaining({ level: "warn", event: "mail.capped", kind: "verify", scope: "day" })]);
    noSecretsLogged();
  });

  it("gives up on a send that takes longer than the deadline, as a timeout", async () => {
    vi.useFakeTimers();
    try {
      const send = vi.fn(() => new Promise<void>(() => {}));
      const outcome = deliverMail(configured, "reset", { id: "u1", email: EMAIL }, content, send);
      await vi.advanceTimersByTimeAsync(MAIL_DEADLINE_MS);
      expect(await outcome).toBe("failed");
      expect(events()).toEqual([expect.objectContaining({ level: "error", event: "mail.failed", kind: "reset", errorClass: "timeout", outcome: "unknown" })]);
    } finally {
      vi.useRealTimers();
    }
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
    expect(events()).toEqual([expect.objectContaining({ level: "error", event: "mail.failed", kind: "reset", errorClass: "rejected", outcome: "not_sent" })]);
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
