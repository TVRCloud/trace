/// <reference types="node" />
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { VOCAB } from "./capture-format";

// The phone masks a message with its own copy of the word list (MessageFormat.kt). The two must be the same set,
// or the phone sends words the server would hide (or the reverse). This reads the Kotlin file and fails on drift.

const KOTLIN = join(import.meta.dirname, "../../../../mobile/android/app/src/main/kotlin/com/trace/app/capture/MessageFormat.kt");

function kotlinVocab(): Set<string> {
  const source = readFileSync(KOTLIN, "utf8");
  const match = /val VOCAB: Set<String> = """([\s\S]*?)""".trim\(\)/.exec(source);
  if (!match?.[1]) throw new Error("MessageFormat.kt: the VOCAB word list was not found");
  return new Set(match[1].split(/\s+/).filter(Boolean));
}

describe("capture outline vocabulary", () => {
  it("is the same list on the server and the phone", () => {
    const phone = kotlinVocab();
    expect([...VOCAB].filter((w) => !phone.has(w)), "only on the server").toEqual([]);
    expect([...phone].filter((w) => !VOCAB.has(w)), "only on the phone").toEqual([]);
  });

  it("holds the mandate words and no names", () => {
    for (const w of ["mandate", "autopay", "revoked", "nach", "standing", "instruction", "cancelled"]) expect(VOCAB.has(w), w).toBe(true);
    expect(VOCAB.has("netflix")).toBe(false);
  });
});
