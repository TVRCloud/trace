import { describe, expect, it } from "vitest";
import { OUTBOX_MAX_WAIT_MS, WRITE_BUDGET_MS, WRITE_RETRIES, backoffDelay, outboxRetryDelay, rateLimitDelay, shouldRetryWrite } from "./retry";

describe("backoffDelay", () => {
  it("doubles from one second", () => {
    expect(backoffDelay(1, 0.5)).toBe(1000);
    expect(backoffDelay(2, 0.5)).toBe(2000);
    expect(backoffDelay(3, 0.5)).toBe(4000);
  });

  it("spreads each wait by half either way", () => {
    expect(backoffDelay(2, 0)).toBe(1000);
    expect(backoffDelay(2, 0.999)).toBe(2998);
  });
});

describe("rateLimitDelay", () => {
  it("follows Retry-After within one to ten seconds", () => {
    expect(rateLimitDelay(3)).toBe(3000);
    expect(rateLimitDelay(0)).toBe(1000);
    expect(rateLimitDelay(120)).toBe(10_000);
    expect(rateLimitDelay(null)).toBe(2000);
  });
});

describe("shouldRetryWrite", () => {
  const base = { attempt: 0, elapsedMs: 0, network: true, status: 0, online: true };

  it("retries a lost connection up to the limit", () => {
    expect(shouldRetryWrite(base)).toBe(true);
    expect(shouldRetryWrite({ ...base, attempt: WRITE_RETRIES - 1 })).toBe(true);
    expect(shouldRetryWrite({ ...base, attempt: WRITE_RETRIES })).toBe(false);
  });

  it("stops once the time budget is spent", () => {
    expect(shouldRetryWrite({ ...base, elapsedMs: WRITE_BUDGET_MS })).toBe(false);
  });

  it("does not retry while the browser says it is offline", () => {
    expect(shouldRetryWrite({ ...base, online: false })).toBe(false);
  });

  it("never retries an answer the server gave, except one 429", () => {
    expect(shouldRetryWrite({ ...base, network: false, status: 400 })).toBe(false);
    expect(shouldRetryWrite({ ...base, network: false, status: 409 })).toBe(false);
    expect(shouldRetryWrite({ ...base, network: false, status: 500 })).toBe(false);
    expect(shouldRetryWrite({ ...base, network: false, status: 429 })).toBe(true);
    expect(shouldRetryWrite({ ...base, network: false, status: 429, attempt: 1 })).toBe(false);
  });
});

describe("outboxRetryDelay", () => {
  it("honours Retry-After, at least a second and at most five minutes", () => {
    expect(outboxRetryDelay(1, 30)).toBe(30_000);
    expect(outboxRetryDelay(1, 0)).toBe(1000);
    expect(outboxRetryDelay(1, 3600)).toBe(OUTBOX_MAX_WAIT_MS);
  });

  it("backs off from five seconds when the server sent no wait", () => {
    expect(outboxRetryDelay(1, null, 0.5)).toBe(5000);
    expect(outboxRetryDelay(2, null, 0.5)).toBe(10_000);
    expect(outboxRetryDelay(3, null, 0)).toBe(10_000);
    expect(outboxRetryDelay(20, null, 0.5)).toBe(OUTBOX_MAX_WAIT_MS);
  });
});
