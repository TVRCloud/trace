import { RESEND_COOLDOWN_SECONDS } from "@trace/shared/schemas/auth";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  cooldownAnnouncement,
  cooldownFromRetryAfter,
  cooldownKey,
  formatCountdown,
  nextTickMs,
  readCooldownEnd,
  saveCooldownEnd,
  secondsLeft,
} from "./cooldown";

const memoryStorage = () => {
  const items = new Map<string, string>();
  return {
    items,
    getItem: (k: string) => items.get(k) ?? null,
    setItem: (k: string, v: string) => void items.set(k, v),
    removeItem: (k: string) => void items.delete(k),
  };
};

describe("countdown with the clock running", () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date("2026-12-11T10:00:00Z"));
  });
  afterEach(() => vi.useRealTimers());

  it("reads 1:00, then 0:59 a second later, down to 0:01 and then free", () => {
    const endsAt = Date.now() + RESEND_COOLDOWN_SECONDS * 1000;
    expect(formatCountdown(secondsLeft(endsAt, Date.now()))).toBe("1:00");
    vi.advanceTimersByTime(1000);
    expect(formatCountdown(secondsLeft(endsAt, Date.now()))).toBe("0:59");
    vi.advanceTimersByTime(58_000);
    expect(formatCountdown(secondsLeft(endsAt, Date.now()))).toBe("0:01");
    vi.advanceTimersByTime(1000);
    expect(secondsLeft(endsAt, Date.now())).toBe(0);
  });

  it("ticks on the whole second, also after a reload mid-second", () => {
    const endsAt = Date.now() + 60_000;
    expect(nextTickMs(endsAt, Date.now())).toBe(1000);
    vi.advanceTimersByTime(1250);
    expect(nextTickMs(endsAt, Date.now())).toBe(750);
    vi.advanceTimersByTime(60_000);
    expect(nextTickMs(endsAt, Date.now())).toBe(0);
  });

  it("keeps a saved wait across a reload and drops it once passed", () => {
    const storage = memoryStorage();
    const key = cooldownKey("reset", "Person@Example.com ")!;
    saveCooldownEnd(key, Date.now() + 60_000, storage);
    vi.advanceTimersByTime(30_000);
    const endsAt = readCooldownEnd(key, Date.now(), storage);
    expect(secondsLeft(endsAt, Date.now())).toBe(30);
    vi.advanceTimersByTime(30_000);
    expect(readCooldownEnd(key, Date.now(), storage)).toBeNull();
    expect(storage.items.size).toBe(0);
  });

  it("ignores a saved value that is odd or more than an hour away", () => {
    const storage = memoryStorage();
    storage.setItem("k1", "not a number");
    storage.setItem("k2", String(Date.now() + 2 * 60 * 60 * 1000));
    expect(readCooldownEnd("k1", Date.now(), storage)).toBeNull();
    expect(readCooldownEnd("k2", Date.now(), storage)).toBeNull();
  });
});

describe("storage that fails", () => {
  it("works without storage, and when it throws", () => {
    const throwing = {
      getItem: () => {
        throw new Error("blocked");
      },
      setItem: () => {
        throw new Error("full");
      },
      removeItem: () => {},
    };
    expect(readCooldownEnd("k", 0, undefined)).toBeNull();
    expect(readCooldownEnd("k", 0, throwing)).toBeNull();
    expect(() => saveCooldownEnd("k", 1, throwing)).not.toThrow();
    expect(() => saveCooldownEnd("k", 1, undefined)).not.toThrow();
  });
});

describe("cooldownKey", () => {
  it("is per kind and email, ignores case and spaces, and never holds the address", () => {
    const key = cooldownKey("verify", "person@example.com")!;
    expect(cooldownKey("verify", "  PERSON@example.com")).toBe(key);
    expect(cooldownKey("reset", "person@example.com")).not.toBe(key);
    expect(cooldownKey("verify", "other@example.com")).not.toBe(key);
    expect(key).not.toContain("person");
    expect(cooldownKey("verify", "  ")).toBeNull();
  });
});

describe("copy", () => {
  it("formats minutes and seconds", () => {
    expect(formatCountdown(59)).toBe("0:59");
    expect(formatCountdown(60)).toBe("1:00");
    expect(formatCountdown(900)).toBe("15:00");
    expect(formatCountdown(-3)).toBe("0:00");
  });

  it("announces whole minutes, rounded up", () => {
    expect(cooldownAnnouncement(60)).toBe("You can send another in 1 minute.");
    expect(cooldownAnnouncement(5)).toBe("You can send another in 1 minute.");
    expect(cooldownAnnouncement(61)).toBe("You can send another in 2 minutes.");
    expect(cooldownAnnouncement(900)).toBe("You can send another in 15 minutes.");
  });

  it("uses Retry-After when sent, else the usual gap", () => {
    expect(cooldownFromRetryAfter(840)).toBe(840);
    expect(cooldownFromRetryAfter(null)).toBe(RESEND_COOLDOWN_SECONDS);
    expect(cooldownFromRetryAfter(0)).toBe(RESEND_COOLDOWN_SECONDS);
  });
});
