import type { QueryClient } from "@tanstack/react-query";
import { useSyncExternalStore } from "react";
import { newId } from "@trace/shared/id";
import { ApiError, describeError } from "./api-error";
import { isReachable, subscribeConnection } from "./connection";
import { type OutboxEntry, type OutboxKind, addEntry, dependenciesOf, nextToSend, parseEntries } from "./outbox-queue";
import { OUTBOX_REFRESH, sendEntry } from "./outbox-senders";

// Saves waiting for the connection (issue #56, "Save when connection is
// back"). The list lives in this browser's localStorage so it survives a
// reload; every read and write is guarded because storage can be blocked or
// full. Sign-out clears it, so nothing of one account lingers for the next.

const STORAGE_KEY = "trace.outbox.v1";

let entries: OutboxEntry[] = load();
const listeners = new Set<() => void>();

function load(): OutboxEntry[] {
  try {
    return parseEntries(localStorage.getItem(STORAGE_KEY));
  } catch {
    // Storage blocked (private window, policy): the list only lives in memory.
    return [];
  }
}

function persist() {
  try {
    if (entries.length) localStorage.setItem(STORAGE_KEY, JSON.stringify(entries));
    else localStorage.removeItem(STORAGE_KEY);
  } catch {
    // Storage full or blocked: the list still works for this tab.
  }
}

function set(next: OutboxEntry[], save = true) {
  entries = next;
  if (save) persist();
  for (const listener of listeners) listener();
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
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
  set(addEntry(entries, entry));
}

/** Takes an entry off the list (sent from its form, or discarded). */
export function removeEntry(key: string) {
  set(entries.filter((e) => e.key !== key));
}

/** Empties the list (sign-out). */
export function clearOutbox() {
  set([]);
}

let flushing = false;

/** Sends what waits, oldest first, one at a time; stops at the first lost connection. */
export async function flushOutbox() {
  const userId = currentUserId();
  if (flushing || !client || !userId || !navigator.onLine) return;
  flushing = true;
  try {
    for (let entry = nextToSend(entries, userId); entry; entry = nextToSend(entries, userId)) {
      const current = entry;
      set(entries.map((e) => (e.key === current.key ? { ...e, status: "sending" } : e)));
      try {
        await sendEntry(current);
        set(entries.filter((e) => e.key !== current.key));
        for (const key of OUTBOX_REFRESH[current.kind]) void client.invalidateQueries({ queryKey: [...key] });
      } catch (error) {
        if (error instanceof ApiError && error.network) {
          set(entries.map((e) => (e.key === current.key ? { ...e, status: "pending" } : e)));
          return;
        }
        set(entries.map((e) => (e.key === current.key ? { ...e, status: "failed", error: describeError(error, "save this") } : e)));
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
    if (e.key === STORAGE_KEY) set(load(), false);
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
    stopConnection();
    window.removeEventListener("online", flush);
    window.removeEventListener("focus", flush);
    document.removeEventListener("visibilitychange", onVisible);
    window.removeEventListener("storage", onStorage);
  };
}

/** The toast after "Save when connection is back". */
export const QUEUED_MESSAGE = "Saved on this device. It goes to Trace when you're back online.";
