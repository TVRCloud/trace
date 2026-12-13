import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { CHUNK_RELOAD_KEY, importOrReload, reloadOnce } from "./chunk-reload";

const chunkError = () => new TypeError("Failed to fetch dynamically imported module: https://x/assets/a.js");

let store: Map<string, string>;
let reload: ReturnType<typeof vi.fn>;

beforeEach(() => {
  store = new Map();
  reload = vi.fn();
  vi.stubGlobal("sessionStorage", {
    getItem: (k: string) => store.get(k) ?? null,
    setItem: (k: string, v: string) => void store.set(k, v),
  });
  vi.stubGlobal("window", { location: { reload } });
});

afterEach(() => vi.unstubAllGlobals());

describe("reloadOnce", () => {
  it("sets the guard key and reloads the first time", () => {
    expect(reloadOnce()).toBe(true);
    expect(store.get(CHUNK_RELOAD_KEY)).toBe("1");
    expect(reload).toHaveBeenCalledTimes(1);
  });

  it("does not reload a second time", () => {
    reloadOnce();
    expect(reloadOnce()).toBe(false);
    expect(reload).toHaveBeenCalledTimes(1);
  });

  it("does not reload when storage throws (no loop guard)", () => {
    vi.stubGlobal("sessionStorage", {
      getItem: () => {
        throw new Error("blocked");
      },
      setItem: () => {
        throw new Error("blocked");
      },
    });
    expect(reloadOnce()).toBe(false);
    expect(reload).not.toHaveBeenCalled();
  });
});

describe("importOrReload", () => {
  it("returns the loaded module", async () => {
    await expect(importOrReload(() => Promise.resolve("mod"), "fallback")).resolves.toBe("mod");
  });

  it("reloads on a chunk error and never settles", async () => {
    let settled = false;
    void importOrReload(() => Promise.reject(chunkError()), "fallback").then(() => (settled = true));
    await new Promise((r) => setTimeout(r, 0));
    expect(reload).toHaveBeenCalledTimes(1);
    expect(settled).toBe(false);
  });

  it("returns the fallback when it already reloaded", async () => {
    store.set(CHUNK_RELOAD_KEY, "1");
    await expect(importOrReload(() => Promise.reject(chunkError()), "fallback")).resolves.toBe("fallback");
    expect(reload).not.toHaveBeenCalled();
  });

  it("rethrows other errors", async () => {
    await expect(importOrReload(() => Promise.reject(new Error("boom")), "fallback")).rejects.toThrow("boom");
  });
});
