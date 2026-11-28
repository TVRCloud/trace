import { Hono } from "hono";
import { HTTPException } from "hono/http-exception";
import type { ApiErrorBody } from "@trace/shared";
import { describe, expect, it } from "vitest";
import { normalizeAuthError, notFound, onError, parseValidationIssues } from "./errors";

describe("parseValidationIssues", () => {
  it("splits Better Auth's combined message into field issues", () => {
    expect(
      parseValidationIssues(
        "[body.email] Invalid email address; [body.password] Invalid input: expected string, received undefined",
      ),
    ).toEqual([
      { path: "email", message: "Invalid email address" },
      { path: "password", message: "Invalid input: expected string, received undefined" },
    ]);
  });

  it("returns nothing for a plain message", () => {
    expect(parseValidationIssues("Password too short")).toEqual([]);
  });
});

describe("normalizeAuthError", () => {
  const json = (body: unknown, status: number, headers: Record<string, string> = {}) =>
    new Response(body === undefined ? null : JSON.stringify(body), {
      status,
      headers: { "content-type": "application/json", ...headers },
    });

  it("keeps Better Auth's code and message", async () => {
    const res = await normalizeAuthError(
      json({ code: "INVALID_EMAIL_OR_PASSWORD", message: "Invalid email or password" }, 401),
    );
    expect(res.status).toBe(401);
    expect(await res.json()).toEqual({ code: "INVALID_EMAIL_OR_PASSWORD", message: "Invalid email or password" });
  });

  it("gives validation errors per-field issues", async () => {
    const res = await normalizeAuthError(
      json({ code: "VALIDATION_ERROR", message: "[body.email] Invalid email address" }, 400),
    );
    const body = (await res.json()) as ApiErrorBody;
    expect(body.code).toBe("VALIDATION_ERROR");
    expect(body.issues).toEqual([{ path: "email", message: "Invalid email address" }]);
  });

  it("adds RATE_LIMITED and a standard Retry-After to the rate limiter's 429", async () => {
    const res = await normalizeAuthError(
      json({ message: "Too many requests. Please try again later." }, 429, { "x-retry-after": "10" }),
    );
    expect(res.headers.get("retry-after")).toBe("10");
    expect(((await res.json()) as ApiErrorBody).code).toBe("RATE_LIMITED");
  });

  it("fills an empty body", async () => {
    const res = await normalizeAuthError(new Response(null, { status: 404 }));
    expect(await res.json()).toEqual({ code: "NOT_FOUND", message: "Not found." });
  });
});

describe("global handlers", () => {
  const app = new Hono();
  app.get("/boom", () => {
    throw new Error("database exploded: secret details");
  });
  app.get("/teapot", () => {
    throw new HTTPException(403, { message: "Not yours." });
  });
  app.notFound(notFound);
  app.onError(onError);

  it("returns JSON 404 for unknown routes", async () => {
    const res = await app.request("/nope");
    expect(res.status).toBe(404);
    expect(await res.json()).toEqual({ code: "NOT_FOUND", message: "No such endpoint." });
  });

  it("hides crash details behind a generic 500", async () => {
    const original = console.error;
    console.error = () => {};
    const res = await app.request("/boom");
    console.error = original;
    expect(res.status).toBe(500);
    const body = (await res.json()) as ApiErrorBody;
    expect(body.code).toBe("INTERNAL_ERROR");
    expect(JSON.stringify(body)).not.toContain("secret");
  });

  it("keeps an HTTPException's status and message", async () => {
    const res = await app.request("/teapot");
    expect(res.status).toBe(403);
    expect(await res.json()).toEqual({ code: "FORBIDDEN", message: "Not yours." });
  });
});
