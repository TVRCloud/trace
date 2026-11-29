import { afterEach, describe, expect, it, vi } from "vitest";
import { createApiClient } from "./index";

afterEach(() => vi.unstubAllGlobals());

/** Calls a JSON write and returns the headers fetch received. */
async function sentHeaders(client: ReturnType<typeof createApiClient>) {
  const fetchMock = vi.fn(async () => new Response("{}", { status: 200, headers: { "content-type": "application/json" } }));
  vi.stubGlobal("fetch", fetchMock);
  await client.api.admin.config[":key"].$put({ param: { key: "auth_look" }, json: { value: "sheet", expectedUpdatedAt: null } });
  const [input, init] = fetchMock.mock.calls[0] as unknown as [Request | string, RequestInit | undefined];
  return new Headers(input instanceof Request ? input.headers : init?.headers);
}

describe("createApiClient", () => {
  it("sends JSON writes as application/json and keeps the extra headers", async () => {
    const headers = await sentHeaders(createApiClient("https://app.test", {}, () => ({ "x-trace-client": "web/1.0.0" })));
    expect(headers.get("content-type")).toMatch(/^application\/json/);
    expect(headers.get("x-trace-client")).toBe("web/1.0.0");
  });

  it("documents the trap: headers in init replace the JSON content type", async () => {
    const headers = await sentHeaders(createApiClient("https://app.test", { headers: { "x-trace-client": "web/1.0.0" } }));
    // If this ever starts passing JSON through, the warning on createApiClient can go; until then the web must use the third argument.
    expect(headers.get("content-type") ?? "").not.toMatch(/^application\/json/);
  });
});
