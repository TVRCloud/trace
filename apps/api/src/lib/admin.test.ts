import { describe, expect, it } from "vitest";
import { isAdmin, isAppOrigin } from "./admin";

describe("isAdmin", () => {
  it("is true only for the admin role", () => {
    expect(isAdmin({ role: "admin" })).toBe(true);
    expect(isAdmin({ role: "user" })).toBe(false);
    expect(isAdmin({})).toBe(false);
  });
});

describe("isAppOrigin", () => {
  const prod = "https://app.trace-money.workers.dev/";
  const dev = "http://localhost:5173";

  it("production accepts only the exact origin", () => {
    expect(isAppOrigin("https://app.trace-money.workers.dev", prod)).toBe(true);
    expect(isAppOrigin("https://evil.example", prod)).toBe(false);
    expect(isAppOrigin("http://localhost:5173", prod)).toBe(false);
    expect(isAppOrigin("https://app.trace-money.workers.dev.evil.example", prod)).toBe(false);
    expect(isAppOrigin(undefined, prod)).toBe(false);
  });

  it("local development accepts any localhost port, but nothing else", () => {
    expect(isAppOrigin("http://localhost:5173", dev)).toBe(true);
    expect(isAppOrigin("http://localhost:5174", dev)).toBe(true);
    expect(isAppOrigin("http://127.0.0.1:5173", dev)).toBe(true);
    expect(isAppOrigin("https://localhost:5173", dev)).toBe(false);
    expect(isAppOrigin("http://localhost.evil.example", dev)).toBe(false);
    expect(isAppOrigin("not a url", dev)).toBe(false);
  });
});
