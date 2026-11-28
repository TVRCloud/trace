import { describe, expect, it } from "vitest";
import { resolveApiUrl } from "./api-url";

describe("resolveApiUrl", () => {
  it("uses an explicit URL first", () => {
    expect(resolveApiUrl({ explicit: "https://api.trace-money.workers.dev", hostUri: "192.168.0.172:8081", dev: true })).toBe(
      "https://api.trace-money.workers.dev",
    );
  });

  it("in development, points at the Metro host on the API port", () => {
    expect(resolveApiUrl({ hostUri: "192.168.0.172:8081", dev: true })).toBe("http://192.168.0.172:8787");
  });

  it("never guesses outside development", () => {
    expect(resolveApiUrl({ hostUri: "192.168.0.172:8081", dev: false })).toBeUndefined();
    expect(resolveApiUrl({ dev: true })).toBeUndefined();
  });
});
