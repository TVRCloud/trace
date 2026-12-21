import type { QueryClient } from "@tanstack/react-query";
import { useSyncExternalStore } from "react";
import { newId } from "@trace/shared/id";
import { ApiError, describeError } from "./api-error";
import { isReachable, subscribeConnection } from "./connection";
import { deviceOwner, onOwnerChange } from "./device-owner";
import { type OutboxEntry, type OutboxKind, addEntry, dependenciesOf, failDependents, isFinalFailure, mergeStored, nextToSend, parseEntries, rebaseSettings } from "./outbox-queue";
import { OUTBOX_REFRESH, sendEntry } from "./outbox-senders";
import { outboxRetryDelay } from "./retry";
import { onVaultChange, setVaultMerge, vaultDelete, vaultGet, vaultReady, vaultRefresh, vaultSet } from "./vault";

// Saves waiting for the connection (issue #56, "Save when connection is
// back"). The list lives in this browser's localStorage, encrypted (vault.ts),
// so it survives a reload; where the browser can't encrypt it lives in memory
// only. Storage can be blocked or full, so every access is guarded. The list is kept per person ("trace.outbox.v2.<userId>") and only
// while someone is signed in: sign-out, a session that ran out and another
// person signing in clear it (device-owner.ts), so nothing of one account
// lingers for the next.

const STORAGE_PREFIX = "trace.outbox.v2.";

/** The storage key of `owner`'s list; null when nobody is signed in. */
function storageKey(owner: string | null): string | null {
  return owner ? STORAGE_PREFIX + owner : null;
}

// The stored list as the vault last held it, to tell a change from elsewhere (decrypted after load, another tab) from our own writes.
let seen: unknown = null;

let entries: OutboxEntry[] = load();
const listeners = new Set<() => void>();

// Signed in as someone else, or the session ended: the stored list was wiped; show the new owner's.
onOwnerChange(() => {
  resetHold();
  set(load(), false);
});

function load(): OutboxEntry[] {
  const key = storageKey(deviceOwner());
  // Decrypted into memory by the vault after load; empty until then (the vault change below reloads it).
  seen = key ? vaultGet(key) : null;
  return seen ? parseEntries(JSON.stringify(seen)) : [];
}

// A save made before the stored list finished loading is joined with it (by key), never written over it.
setVaultMerge(STORAGE_PREFIX, (stored, current) => mergeStored(parseEntries(JSON.stringify(stored)), current as OutboxEntry[]));

function persist() {
  const key = storageKey(deviceOwner());
  // Nobody signed in: the list stays in this tab's memory only.
  if (!key) return;
  // Only the owner's entries are stored under the owner's key.
  const mine = entries.filter((e) => e.userId === deviceOwner());
  // Before the stored list is loaded an empty list says nothing about it: don't delete what is stored.
  if (!mine.length && !vaultReady()) return;
  if (mine.length) vaultSet(key, mine, false);
  else vaultDelete(key, false);
  seen = mine.length ? mine : null;
}

// The vault finished decrypting (or another tab changed the list): show it, and send what waits.
onVaultChange(() => {
  const key = storageKey(deviceOwner());
  if ((key ? vaultGet(key) : null) === seen) return;
  set(load(), false);
  void flushOutbox();
});

function set(next: OutboxEntry[], save = true) {
  entries = next;
  if (save) persist();
  for (const listener of listeners) listener();
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/** The waiting saves right now (not live). */
export function getOutbox(): OutboxEntry[] {
  return entries;
}

/** The waiting saves, live. */
export function useOutbox(): OutboxEntry[] {
  return useSyncExternalStore(subscribe, () => entries, () => entries);
}

let client: QueryClient | null = null;

function currentUserId(): string | null {
  const session = client?.getQueryData<{ user?: { id?: string } } | null>(["session"]);
  return session?.user?.id ?? null;
}

/**
 * Puts a save that couldn't reach the API on the list. It keeps the same
 * request (the same id), so if the first try did land, sending again returns
 * the same row. A write that points at a queued new account waits for it.
 */
export function enqueue(write: { kind: OutboxKind; entityId: string | null; input: unknown; base?: number; label: string; draft: unknown }) {
  const userId = currentUserId();
  if (!userId) return;
  const entry: OutboxEntry = {
    ...write,
    key: newId(),
    userId,
    createdAt: Date.now(),
    status: "pending",
    dependsOn: dependenciesOf(entries, write.input, write.entityId),
  };
  set(failDependents(addEntry(entries, entry)));
}

/** Takes an entry off the list (sent from its form, or discarded). */
export function removeEntry(key: string) {
  set(entries.filter((e) => e.key !== key));
}

/** After a settings edit went through online: queued settings fields it replaced are dropped and the rest is based on its updatedAt. */
export function rebaseQueuedSettings(updatedAt: number, saved: object) {
  if (!entries.some((e) => e.kind === "settings.update")) return;
  set(rebaseSettings(entries, updatedAt, saved));
}

/** Empties the list (sign-out). */
export function clearOutbox() {
  resetHold();
  set([]);
}

let flushing = false;

// After a 429 or a 5xx the list waits before sending again (Retry-After or backoff), whatever triggers a flush.
let holdUntil = 0;
let holdTimer: ReturnType<typeof setTimeout> | undefined;
let serverFailures = 0;

function holdFor(ms: number) {
  holdUntil = Date.now() + ms;
  clearTimeout(holdTimer);
  holdTimer = setTimeout(() => void flushOutbox(), ms);
}

function resetHold() {
  holdUntil = 0;
  serverFailures = 0;
  clearTimeout(holdTimer);
  holdTimer = undefined;
}

/**
 * Sends what waits, oldest first, one at a time. Stops at the first lost
 * connection (sent again on reconnect), 429 or 5xx (sent again after
 * Retry-After or a backoff). Only another 4xx fails an entry, and the entries
 * that need it fail with it.
 */
export async function flushOutbox() {
  const userId = currentUserId();
  if (flushing || !client || !userId || !navigator.onLine || Date.now() < holdUntil) return;
  flushing = true;
  try {
    for (let entry = nextToSend(entries, userId); entry; entry = nextToSend(entries, userId)) {
      const current = entry;
      set(entries.map((e) => (e.key === current.key ? { ...e, status: "sending" } : e)));
      try {
        await sendEntry(current);
        serverFailures = 0;
        set(entries.filter((e) => e.key !== current.key));
        for (const key of OUTBOX_REFRESH[current.kind]) void client.invalidateQueries({ queryKey: [...key] });
      } catch (error) {
        if (error instanceof ApiError && !isFinalFailure(error)) {
          set(entries.map((e) => (e.key === current.key ? { ...e, status: "pending" } : e)));
          if (error.code === "IDEMPOTENCY_IN_PROGRESS") {
            // The first try of this same key is still running: a short hold, then the same key again.
            holdFor(2000);
          } else if (error.status === 429 || error.status >= 500) {
            serverFailures += 1;
            holdFor(outboxRetryDelay(serverFailures, error.status === 429 ? error.retryAfterSeconds : null));
          }
          return;
        }
        // A 4xx (or a bug): this entry needs the person, and so does everything waiting on it.
        set(failDependents(entries.map((e) => (e.key === current.key ? { ...e, status: "failed", error: describeError(error, "save this") } : e))));
      }
    }
  } finally {
    flushing = false;
  }
}

/** Starts sending on reconnect, on return to the tab, and now; reloads failed reads on reconnect. Returns the cleanup. */
export function startOutbox(queryClient: QueryClient): () => void {
  client = queryClient;
  const flush = () => void flushOutbox();
  const onVisible = () => {
    if (document.visibilityState === "visible") flush();
  };
  window.addEventListener("online", flush);
  window.addEventListener("focus", flush);
  document.addEventListener("visibilitychange", onVisible);
  // Another tab changed the list.
  const onStorage = (e: StorageEvent) => {
    if (e.key !== null && e.key === storageKey(deviceOwner())) void vaultRefresh(e.key);
  };
  window.addEventListener("storage", onStorage);
  // Reachable again (a request or the health check answered): send what waits and reload what failed.
  let wasReachable = isReachable();
  const stopConnection = subscribeConnection(() => {
    const now = isReachable();
    if (now && !wasReachable) {
      flush();
      void queryClient.refetchQueries({ type: "active", predicate: (q) => q.state.status === "error" });
    }
    wasReachable = now;
  });
  flush();
  return () => {
    resetHold();
    stopConnection();
    window.removeEventListener("online", flush);
    window.removeEventListener("focus", flush);
    document.removeEventListener("visibilitychange", onVisible);
    window.removeEventListener("storage", onStorage);
  };
}

/** The toast after "Save when connection is back". */
export const QUEUED_MESSAGE = "Saved on this device. It goes to Trace when you're back online.";
