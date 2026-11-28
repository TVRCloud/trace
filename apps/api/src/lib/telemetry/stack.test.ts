import { describe, expect, it } from "vitest";
import { parseStack } from "./stack";

describe("parseStack", () => {
  it("turns V8 frames into Sentry frames, oldest first", () => {
    const stack = ["Error: boom", "    at handler (src/modules/x.ts:10:5)", "    at async run (node_modules/hono/dist/x.js:3:1)", "    at src/index.ts:2:9"].join("\n");
    const frames = parseStack(stack);
    expect(frames).toHaveLength(3);
    expect(frames[2]).toEqual({ function: "handler", filename: "src/modules/x.ts", lineno: 10, colno: 5, in_app: true });
    expect(frames[1]!.in_app).toBe(false);
    expect(frames[0]).toMatchObject({ filename: "src/index.ts", lineno: 2 });
  });

  it("returns nothing for a missing stack", () => {
    expect(parseStack(undefined)).toEqual([]);
  });
});
