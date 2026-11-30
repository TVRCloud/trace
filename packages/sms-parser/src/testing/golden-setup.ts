import { BANK_PARSERS } from "../registry";
import { parseObserver } from "../parse";
import type { CaptureParse } from "../types";

// Records every message the tests parse, with the answer, so the Kotlin port in apps/mobile can be checked against
// the same messages (golden/parse-golden.json). Only active when EXPORT_GOLDEN names an output file.

type Proc = { env: Record<string, string | undefined>; getBuiltinModule(id: string): { appendFileSync(path: string, data: string): void } };
const proc = (globalThis as unknown as { process?: Proc }).process;
const out = proc?.env.EXPORT_GOLDEN;

/** The parse as JSON: dates as epoch milliseconds, fields that are undefined left out. */
export function plainParse(parse: CaptureParse): Record<string, unknown> {
  const plain: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(parse)) {
    if (value === undefined) continue;
    plain[key] = value instanceof Date ? value.getTime() : value;
  }
  return plain;
}

if (proc && out) {
  const fs = proc.getBuiltinModule("node:fs");
  parseObserver.current = ({ text, receivedAt, source, parsers, result }) => {
    // Only the real registry and the "no bank parsers" generic parser are ported; tests with their own lists are not.
    const registry = parsers === BANK_PARSERS || parsers.length === BANK_PARSERS.length ? "all" : parsers.length === 0 ? "none" : null;
    if (!registry) return;
    fs.appendFileSync(
      out,
      `${JSON.stringify({ text, receivedAt: receivedAt.getTime(), sender: source?.sender ?? null, packageName: source?.packageName ?? null, registry, expect: plainParse(result) })}\n`,
    );
  };
}
