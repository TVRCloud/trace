import { Hono } from "hono";
import { describe, expect, it } from "vitest";
import { rejectCrossOrigin } from "./origin";

const ENV = { BETTER_AUTH_URL: "https://app.example.com" };
const app = new Hono();
app.use("*", rejectCrossOrigin as never);
app.all("*", (c) => c.text("ok"));

const call = (method: string, headers: Record<string, string> = {}) =>
  app.request("/x", { method, headers: { "content-type": "application/json", ...headers }, body: method === "DELETE" || method === "GET" ? undefined : "{}" }, ENV);

describe("rejectCrossOrigin", () => {
  it("lets reads through whatever the headers say", async () => {
    expect((await call("GET", { "sec-fetch-site": "cross-site" })).status).toBe(200);
  });

  it("allows the app's own origin and same-origin, same-site and none", async () => {
    for (const site of ["same-origin", "same-site", "none"]) {
      expect((await call("POST", { origin: "https://app.example.com", "sec-fetch-site": site })).status).toBe(200);
    }
  });

  it("allows the mobile app: no Origin and no Sec-Fetch-Site", async () => {
    expect((await call("PATCH")).status).toBe(200);
  });

  it("refuses cross-site writes, even with a matching Origin", async () => {
    expect((await call("POST", { origin: "https://app.example.com", "sec-fetch-site": "cross-site" })).status).toBe(403);
    expect((await call("DELETE", { "sec-fetch-site": "cross-site" })).status).toBe(403);
  });

  it("still refuses another Origin and a non-JSON body", async () => {
    expect((await call("POST", { origin: "https://evil.example" })).status).toBe(403);
    expect((await call("POST", { "content-type": "text/plain" })).status).toBe(403);
  });
});
