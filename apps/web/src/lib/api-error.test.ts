import { describe, expect, it } from "vitest";
import { ApiError, canRetry, conflictCurrent, describeError, isUnexpected, ok, readError, toApiError } from "./api-error";

function response(status: number, body: unknown, headers: Record<string, string> = {}) {
  return { ok: status >= 200 && status < 300, status, headers: new Headers(headers), json: async () => body };
}

describe("ok", () => {
  it("returns the body of a 2xx answer", async () => {
    await expect(ok(response(200, { id: "a" }))).resolves.toEqual({ id: "a" });
  });

  it("throws the API's code, message, issues and request id", async () => {
    const error = await ok(response(400, { code: "VALIDATION_ERROR", message: "Enter an amount", issues: [{ path: "amount", message: "Enter an amount" }] }, { "x-request-id": "ray-1" })).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({ status: 400, code: "VALIDATION_ERROR", message: "Enter an amount", requestId: "ray-1", network: false });
    expect((error as ApiError).issues).toHaveLength(1);
  });

  it("turns a fetch that throws into a network error", async () => {
    const error = await ok(Promise.reject(new TypeError("Failed to fetch"))).catch((e: unknown) => e);
    expect(error).toMatchObject({ status: 0, code: "NETWORK", network: true, timeout: false });
  });

  it("turns our timeout into a timeout error", async () => {
    const timeout = Object.assign(new Error("signal timed out"), { name: "TimeoutError" });
    const error = await ok(Promise.reject(timeout)).catch((e: unknown) => e);
    expect(error).toMatchObject({ code: "TIMEOUT", network: true, timeout: true });
  });
});

describe("readError", () => {
  it("falls back to a code for the status when the body is not ours", async () => {
    const error = await readError(response(502, "<html>"));
    expect(error).toMatchObject({ status: 502, code: "INTERNAL_ERROR" });
  });

  it("reads Retry-After seconds", async () => {
    const error = await readError(response(429, { code: "RATE_LIMITED", message: "Too many" }, { "retry-after": "30" }));
    expect(error.retryAfterSeconds).toBe(30);
  });
});

describe("toApiError", () => {
  it("leaves bugs and plain aborts as they are", () => {
    const bug = new RangeError("bad");
    expect(toApiError(bug)).toBe(bug);
    const abort = Object.assign(new Error("aborted"), { name: "AbortError" });
    expect(toApiError(abort)).toBe(abort);
  });
});

describe("describeError", () => {
  const err = (status: number, code = "X", message = "Server text", extra: Partial<ConstructorParameters<typeof ApiError>[0]> = {}) =>
    new ApiError({ status, code, message, ...extra });

  it("never says Failed to fetch for a lost connection", () => {
    const text = describeError(toApiError(new TypeError("Failed to fetch")), "load your accounts");
    expect(text).toBe("Couldn't load your accounts. Check your connection and try again.");
  });

  it("names a slow connection for a timeout", () => {
    expect(describeError(err(0, "TIMEOUT", "", { timeout: true }), "save the budget")).toBe("Couldn't save the budget: the connection is too slow. Try again.");
  });

  it("has plain copy for 401, 404, 409, 429 and 5xx", () => {
    expect(describeError(err(401), "x")).toMatch(/signed out/);
    expect(describeError(err(404), "x")).toMatch(/no longer exists/);
    expect(describeError(err(409, "CONFLICT", "", { body: { current: { id: "a" } } }), "x")).toBe("Changed on another device. Showing the latest.");
    expect(describeError(err(409, "CONFLICT", "You already have a budget for Food"), "x")).toBe("You already have a budget for Food");
    expect(describeError(err(429, "RATE_LIMITED", "", { retryAfterSeconds: 300 }), "x")).toBe("Too many tries. Wait 5 minutes and try again.");
    expect(describeError(err(503), "x")).toMatch(/on our side/);
  });

  it("shows the API's own message for other 4xx", () => {
    expect(describeError(err(409, "IN_USE", "Archive it instead"), "x")).toBe("Archive it instead");
  });

  it("stays generic for anything that is not an API error", () => {
    expect(describeError(new Error("Cannot read properties of undefined"), "save")).toBe("Couldn't save. Try again.");
  });
});

describe("canRetry and isUnexpected", () => {
  it("retries connection and server failures, not validation", () => {
    expect(canRetry(new ApiError({ status: 0, code: "NETWORK", message: "" }))).toBe(true);
    expect(canRetry(new ApiError({ status: 500, code: "INTERNAL_ERROR", message: "" }))).toBe(true);
    expect(canRetry(new ApiError({ status: 400, code: "VALIDATION_ERROR", message: "" }))).toBe(false);
  });

  it("reports only 5xx and bugs", () => {
    expect(isUnexpected(new ApiError({ status: 404, code: "NOT_FOUND", message: "" }))).toBe(false);
    expect(isUnexpected(new ApiError({ status: 0, code: "NETWORK", message: "" }))).toBe(false);
    expect(isUnexpected(new ApiError({ status: 500, code: "INTERNAL_ERROR", message: "" }))).toBe(true);
    expect(isUnexpected(new TypeError("x is not a function"))).toBe(true);
  });
});

describe("conflictCurrent", () => {
  it("returns the current row a 409 CONFLICT carries", () => {
    const error = new ApiError({ status: 409, code: "CONFLICT", message: "", body: { code: "CONFLICT", message: "", current: { id: "t1", amount: 5 } } });
    expect(conflictCurrent(error)).toEqual({ id: "t1", amount: 5 });
  });

  it("is null for other failures", () => {
    expect(conflictCurrent(new ApiError({ status: 409, code: "IN_USE", message: "", body: { current: {} } }))).toBeNull();
    expect(conflictCurrent(new Error("x"))).toBeNull();
  });
});
