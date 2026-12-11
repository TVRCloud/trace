import { beforeEach, describe, expect, it, vi } from "vitest";
import { mailConfigured, sendMail } from "./transport";

// worker-mailer imports cloudflare:sockets, which only the Workers runtime has: replaced here.
const send = vi.fn(async () => {});
vi.mock("worker-mailer", () => ({ WorkerMailer: { send }, LogLevel: { NONE: 4 } }));

beforeEach(() => send.mockClear());

const message = { to: "person@example.com", subject: "S", text: "T", html: "<p>T</p>" };

describe("mailConfigured", () => {
  it("needs both the address and the app password", () => {
    expect(mailConfigured({})).toBe(false);
    expect(mailConfigured({ GMAIL_USER: "trace@gmail.com" })).toBe(false);
    expect(mailConfigured({ GMAIL_USER: " ", GMAIL_APP_PASSWORD: "abcd" })).toBe(false);
    expect(mailConfigured({ GMAIL_USER: "trace@gmail.com", GMAIL_APP_PASSWORD: "abcd efgh ijkl mnop" })).toBe(true);
  });
});

describe("sendMail", () => {
  it("sends through Gmail over TLS from the first byte, with the app password and no library logging", async () => {
    await sendMail({ GMAIL_USER: "trace@gmail.com", GMAIL_APP_PASSWORD: "abcd efgh ijkl mnop" }, message);
    expect(send).toHaveBeenCalledOnce();
    const [options, email] = send.mock.calls[0] as unknown as [Record<string, unknown>, Record<string, unknown>];
    expect(options).toMatchObject({
      host: "smtp.gmail.com",
      port: 465,
      secure: true,
      credentials: { username: "trace@gmail.com", password: "abcdefghijklmnop" },
      logLevel: 4,
    });
    expect(email).toEqual({ from: { name: "Trace", email: "trace@gmail.com" }, ...message });
  });

  it("uses MAIL_FROM_NAME when set", async () => {
    await sendMail({ GMAIL_USER: "trace@gmail.com", GMAIL_APP_PASSWORD: "x", MAIL_FROM_NAME: "Trace Money" }, message);
    const [, email] = send.mock.calls[0] as unknown as [unknown, { from: { name: string } }];
    expect(email.from.name).toBe("Trace Money");
  });

  it("passes a failure on to the caller", async () => {
    send.mockRejectedValueOnce(new Error("Failed to plain authentication: 535"));
    await expect(sendMail({ GMAIL_USER: "a@gmail.com", GMAIL_APP_PASSWORD: "x" }, message)).rejects.toThrow("535");
  });
});
