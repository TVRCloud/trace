import { describe, expect, it } from "vitest";
import {
  SESSION_MAX_AGE_MS,
  capExpiresAt,
  forceRevokeOtherSessions,
  isFresh,
  isPastMaxAge,
  sessionTokenFrom,
  withoutToken,
} from "./session-policy";

const DAY = 24 * 60 * 60 * 1000;

describe("absolute session limit", () => {
  const created = new Date("2026-01-01T00:00:00Z");

  it("leaves a refresh inside the limit unchanged", () => {
    const proposed = new Date(created.getTime() + 10 * DAY);
    expect(capExpiresAt(created, proposed)).toEqual(proposed);
  });

  it("caps a refresh at createdAt + 30 days", () => {
    const proposed = new Date(created.getTime() + 35 * DAY);
    expect(capExpiresAt(created, proposed).getTime()).toBe(created.getTime() + SESSION_MAX_AGE_MS);
  });

  it("accepts ISO strings, as the cookie cache stores them", () => {
    expect(isPastMaxAge(created.toISOString(), created.getTime() + 29 * DAY)).toBe(false);
    expect(isPastMaxAge(created.toISOString(), created.getTime() + 30 * DAY)).toBe(true);
  });
});

describe("isFresh", () => {
  it("is fresh within a day of sign-in only", () => {
    const now = Date.now();
    expect(isFresh(now - DAY + 1000, now)).toBe(true);
    expect(isFresh(now - DAY, now)).toBe(false);
  });
});

describe("sessionTokenFrom", () => {
  it("returns the token without its signature", () => {
    const headers = new Headers({ cookie: `better-auth.session_token=${encodeURIComponent("abc.sig/+=")}` });
    expect(sessionTokenFrom(headers)).toBe("abc");
  });

  it("returns null without the cookie", () => {
    expect(sessionTokenFrom(new Headers())).toBeNull();
    expect(sessionTokenFrom(undefined)).toBeNull();
  });
});

describe("withoutToken", () => {
  it("removes top-level and session tokens, keeps the rest", () => {
    expect(withoutToken({ token: "t", user: { id: "u" } })).toEqual({ user: { id: "u" } });
    expect(withoutToken({ session: { id: "s", token: "t" }, user: { id: "u" } })).toEqual({
      session: { id: "s" },
      user: { id: "u" },
    });
  });

  it("strips every item of a list (list-sessions)", () => {
    expect(withoutToken([{ id: "a", token: "t1" }, { id: "b", token: "t2" }])).toEqual([{ id: "a" }, { id: "b" }]);
  });

  it("passes null through (signed-out get-session)", () => {
    expect(withoutToken(null)).toBeNull();
  });
});

describe("forceRevokeOtherSessions", () => {
  it("forces revokeOtherSessions on /change-password, even if the client sent false", () => {
    expect(forceRevokeOtherSessions("/change-password", { currentPassword: "a", revokeOtherSessions: false })).toEqual({
      body: { currentPassword: "a", revokeOtherSessions: true },
    });
  });

  it("leaves other paths alone", () => {
    expect(forceRevokeOtherSessions("/sign-in/email", { email: "a" })).toBeUndefined();
  });
});
