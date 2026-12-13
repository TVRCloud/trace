import { isChunkLoadError } from "./chunk-error";

export const CHUNK_RELOAD_KEY = "trace.chunk-reload";

/** A new deploy removed the old code files: reload once to get the new ones. False when it already did (no loop). */
export function reloadOnce(): boolean {
  try {
    if (sessionStorage.getItem(CHUNK_RELOAD_KEY)) return false;
    sessionStorage.setItem(CHUNK_RELOAD_KEY, "1");
  } catch {
    // Without storage there is no loop guard, so don't reload automatically.
    return false;
  }
  window.location.reload();
  return true;
}

/**
 * Runs a lazy import. If its code file is gone (new deploy), reloads once and
 * never settles (the page is going away); if it already reloaded, resolves
 * with `fallback` so the error screen itself can't fail the same way.
 * Other errors pass through.
 */
export async function importOrReload<T>(load: () => Promise<T>, fallback: T): Promise<T> {
  try {
    return await load();
  } catch (error) {
    if (!isChunkLoadError(error)) throw error;
    if (reloadOnce()) return new Promise<T>(() => {});
    return fallback;
  }
}
