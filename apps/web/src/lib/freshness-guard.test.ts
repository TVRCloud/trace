import { describe, expect, it } from "vitest";
// The API client reads `window` on import; this file only reads source text and MONEY_KEYS.
import { vi } from "vitest";
vi.mock("@/lib/api-client", () => ({ api: {} }));
import { MONEY_KEYS } from "./transactions";

// Guards for the stale-data bugs (docs/research/data-freshness-audit.md): a save that does not refresh what it changed
// shows old data after the button turns idle. These read the source, so a new mutation or query has to be accounted for.

const sources = import.meta.glob(["/src/**/*.ts", "/src/**/*.tsx"], { query: "?raw", import: "default", eager: true }) as Record<string, string>;
const code = Object.entries(sources).filter(([path]) => !/\.test\.tsx?$/.test(path));

/** The text of each `useMutation(...)` call, found by matching its parentheses. */
function mutationCalls(text: string): string[] {
  const calls: string[] = [];
  let from = text.indexOf("useMutation(");
  while (from !== -1) {
    let depth = 0;
    let end = from + "useMutation".length;
    for (; end < text.length; end++) {
      if (text[end] === "(") depth++;
      else if (text[end] === ")" && --depth === 0) break;
    }
    calls.push(text.slice(from, end + 1));
    from = text.indexOf("useMutation(", end);
  }
  return calls;
}

/** Mutations that need no refresh, each with why. Keep this list short. */
const NO_REFRESH_NEEDED: Record<string, string> = {};

describe("every mutation refreshes what it changes", () => {
  const found = code.flatMap(([path, text]) => mutationCalls(text).map((call, i) => ({ id: `${path}#${i}`, path, call })));

  it("finds the mutations (the scan itself works)", () => {
    expect(found.length).toBeGreaterThan(20);
  });

  it("has an onSuccess or onSettled that refreshes (refresh helper, invalidateQueries or setQueryData)", () => {
    const bad = found.filter(({ id, call }) => !(id in NO_REFRESH_NEEDED) && !(/\bon(Success|Settled)\b/.test(call) && /refresh\w*|invalidateQueries|setQueryData|\bput\b/.test(call)));
    expect(
      bad.map((b) => b.id),
      "A useMutation with no refresh after it succeeds: refresh what it changes in onSuccess/onSettled and return the promise (docs/guidelines/coding.md), or add it to NO_REFRESH_NEEDED with a reason.",
    ).toEqual([]);
  });

  it("returns the refresh promise instead of firing it with `void`", () => {
    // use-save-settings fires `void` only in its onError (the conflict reload), not after a save.
    const bad = found.filter(({ id, call }) => !id.endsWith("use-save-settings.ts#0") && /void\s+(queryClient|client)\.invalidateQueries/.test(call));
    expect(bad.map((b) => b.id)).toEqual([]);
  });

  it("has no stale allowlist entry", () => {
    const ids = new Set(found.map((f) => f.id));
    expect(Object.keys(NO_REFRESH_NEEDED).filter((id) => !ids.has(id))).toEqual([]);
  });
});

// Query keys whose data does not move when a payment changes, with why. Every other root has to be in MONEY_KEYS.
const NOT_MONEY: Record<string, string> = {
  admin: "admin screens, not the person's money",
  app: "app version and config",
  categories: "names and icons; a category change refreshes plan itself",
  notifications: "inbox",
  recurring: "its own actions refresh it; a payment does not change a series",
  session: "sign-in state",
  settings: "preferences; the currency lock is set in refreshMoney",
};

describe("MONEY_KEYS", () => {
  it("lists every query key root that shows money", () => {
    const roots = new Set<string>();
    for (const [, text] of code) for (const m of text.matchAll(/queryKey:\s*\[\s*"([a-z-]+)"/g)) roots.add(m[1]!);
    const money = new Set(MONEY_KEYS.map((k) => k[0] as string));
    const unaccounted = [...roots].filter((r) => !money.has(r) && !(r in NOT_MONEY));
    expect(unaccounted, "A new query key root: add it to MONEY_KEYS (lib/transactions.ts) if it shows money a payment changes, else to NOT_MONEY here with a reason.").toEqual([]);
    for (const name of ["overview", "plan", "budgets", "trends", "weekly-review", "review", "accounts", "transactions", "transaction"]) expect(money.has(name)).toBe(true);
  });
});
