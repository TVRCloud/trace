// Merges the JSON lines the tests wrote into golden/parse-golden.json: one entry per distinct message, in a stable order.
import { readFileSync, writeFileSync } from "node:fs";

const lines = readFileSync(new URL("../golden/cases.jsonl", import.meta.url), "utf8").split("\n").filter(Boolean);
const byKey = new Map();
for (const line of lines) {
  const c = JSON.parse(line);
  const key = JSON.stringify([c.text, c.receivedAt, c.sender, c.packageName, c.registry]);
  const prior = byKey.get(key);
  if (prior && JSON.stringify(prior.expect) !== JSON.stringify(c.expect)) throw new Error(`Same message, two answers: ${c.text}`);
  byKey.set(key, c);
}
const all = [...byKey.entries()].sort(([a], [b]) => (a < b ? -1 : 1)).map(([, c]) => c);
// The speed tests feed hundreds of long messages; a sample of them is enough to keep the Kotlin regexes honest.
const LONG = 3000;
const long = all.filter((c) => c.text.length > LONG);
const keepLong = new Set(long.filter((_, i) => i % Math.ceil(long.length / 40) === 0));
const cases = all.filter((c) => c.text.length <= LONG || keepLong.has(c));
// One message per line: readable diffs, and the Kotlin test reads it with a plain JSON parser.
const body = cases.map((c) => JSON.stringify(c)).join(",\n");
writeFileSync(new URL("../golden/parse-golden.json", import.meta.url), `{"parserVersion":7,"cases":[\n${body}\n]}\n`);
console.log(`golden: ${cases.length} messages`);
