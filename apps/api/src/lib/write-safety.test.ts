import { describe, expect, it } from "vitest";
import { app } from "../index";
import { WRITE_SAFETY, WRITE_SAFETY_KINDS } from "./write-safety";

// Every write route must say why repeating it is safe (ADR 0032, docs/guidelines/coding.md).
const registered = () =>
  [...new Set(app.routes.filter((r) => r.method !== "GET" && r.method !== "ALL").map((r) => `${r.method} ${r.path}`))].sort();

describe("write safety table", () => {
  it("covers every non-GET route", () => {
    const missing = registered().filter((r) => !(r in WRITE_SAFETY));
    expect(
      missing,
      `New write route(s) without a retry-safety entry: ${missing.join(", ")}. Add each to apps/api/src/lib/write-safety.ts and pick how a repeat stays safe: ${Object.keys(WRITE_SAFETY_KINDS).join(", ")} (ADR 0032).`,
    ).toEqual([]);
  });

  it("has no entry for a route that no longer exists", () => {
    const known = new Set(registered());
    expect(Object.keys(WRITE_SAFETY).filter((r) => !known.has(r))).toEqual([]);
  });

  it("uses only the documented kinds", () => {
    for (const kind of Object.values(WRITE_SAFETY)) expect(Object.keys(WRITE_SAFETY_KINDS)).toContain(kind);
  });
});
