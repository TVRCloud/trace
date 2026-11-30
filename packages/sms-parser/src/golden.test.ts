import { describe, expect, it } from "vitest";
import { createCaptureParser, parseCapture } from "./parse";
import { plainParse } from "./testing/golden-setup";

// golden/parse-golden.json is the TypeScript parser's own answer for every message the tests use. The Kotlin port
// in apps/mobile (android/app/.../capture/parser) is checked against the same file, so both parsers stay equal.
// This test fails when the TypeScript parser changes without the file being rebuilt: run
// `pnpm --filter @trace/sms-parser golden`, then port the change to Kotlin until its GoldenTest passes again.

type Golden = {
  parserVersion: number;
  cases: { text: string; receivedAt: number; sender: string | null; packageName: string | null; registry: "all" | "none"; expect: Record<string, unknown> }[];
};
type Proc = { getBuiltinModule(id: string): { readFileSync(path: string, encoding: string): string } };
const proc = (globalThis as unknown as { process: Proc }).process;
const here = (import.meta as unknown as { dirname: string }).dirname;
const golden = JSON.parse(proc.getBuiltinModule("node:fs").readFileSync(`${here}/../golden/parse-golden.json`, "utf8")) as Golden;
const generic = createCaptureParser([]);

describe("golden messages", () => {
  it("has the messages the tests use", () => {
    expect(golden.cases.length).toBeGreaterThan(2000);
  });

  it("are still read the same way", () => {
    const wrong: string[] = [];
    for (const c of golden.cases) {
      const source = c.sender || c.packageName ? { sender: c.sender ?? undefined, packageName: c.packageName ?? undefined } : undefined;
      const parse = c.registry === "all" ? parseCapture : generic;
      const got = plainParse(parse(c.text, new Date(c.receivedAt), source));
      if (JSON.stringify(got) !== JSON.stringify(c.expect)) wrong.push(c.text.slice(0, 80));
    }
    expect(wrong).toEqual([]);
  });
});
