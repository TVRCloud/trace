import { newId } from "@trace/shared/id";

// The pending-saves list's rules (issue #56), pure so they're tested.
// Writes that could not reach the API wait here and go out in order when the
// connection is back. Deletes are never queued (states.md section 4).

export const OUTBOX_KINDS = [
  "transaction.create",
  "transaction.update",
  "account.create",
  "account.update",
  "budget.create",
  "budget.update",
  "recurring.create",
  "recurring.update",
  "category.create",
  "category.update",
  "settings.update",
] as const;
export type OutboxKind = (typeof OUTBOX_KINDS)[number];

export type OutboxEntry = {
  /** This entry's own key. */
  key: string;
  kind: OutboxKind;
  /** The row the write creates or changes (null for settings). */
  entityId: string | null;
  /** The request body, sent as it is (the same id every time). */
  input: unknown;
  /** For an edit: the row's updatedAt it started from (X-Base-Updated-At), so a newer change elsewhere is a 409, not an overwrite. */
  base?: number;
  /** Short text for lists: "₹249 · Swiggy". */
  label: string;
  /** The form's values, to reopen the form with when the save fails. */
  draft: unknown;
  /** Entries (keys) that must land first: a payment waits for its new account. */
  dependsOn: string[];
  /** The Idempotency-Key every try of this entry sends. Renewed when the body changes (a fold) or a failed entry is released: the same key with another body is refused, and a kept 4xx answer would replay. Absent in older lists: `key` is used. */
  sendKey?: string;
  /** Whose write this is: never sent under another account. */
  userId: string;
  createdAt: number;
  status: "pending" | "sending" | "failed";
  /** Why it failed, in plain words, when status is "failed". */
  error?: string;
  /** The failed entry (key) this one failed with: it needs a row that couldn't be saved. */
  blockedBy?: string;
};

/** Every string value in a request body, one level deep (ids it points at). */
function referencedIds(input: unknown): Set<string> {
  const ids = new Set<string>();
  if (!input || typeof input !== "object") return ids;
  for (const value of Object.values(input as Record<string, unknown>)) if (typeof value === "string") ids.add(value);
  return ids;
}

/** Keys of queued creates this input points at (its account, category or transfer target). */
export function dependenciesOf(entries: OutboxEntry[], input: unknown, entityId: string | null): string[] {
  const ids = referencedIds(input);
  return entries
    .filter((e) => e.kind.endsWith(".create") && e.entityId !== null && e.entityId !== entityId && ids.has(e.entityId))
    .map((e) => e.key);
}

/** The entity an entry's kind is about: "transaction", "account", "settings". */
function entityOf(kind: OutboxKind): string {
  return kind.split(".")[0] ?? kind;
}

/**
 * Adds a write. A second write to the same row while the first still waits
 * folds into it (an edit of a queued create changes the create), so the list
 * never sends stale values after fresh ones. An entry being sent right now is
 * never changed: its request is already on the wire and it leaves the list by
 * key when it lands, so the new write is queued after it instead.
 */
export function addEntry(entries: OutboxEntry[], entry: OutboxEntry): OutboxEntry[] {
  const same = entries.find(
    (e) =>
      e.status !== "sending" &&
      e.userId === entry.userId &&
      entityOf(e.kind) === entityOf(entry.kind) &&
      (entry.entityId === null ? e.entityId === null : e.entityId === entry.entityId),
  );
  if (!same) {
    // An edit of a row whose create is on its way waits for that create (ADR 0032, item 5).
    const creates = entry.entityId === null
      ? []
      : entries.filter((e) => e.entityId === entry.entityId && e.kind.endsWith(".create") && entityOf(e.kind) === entityOf(entry.kind)).map((e) => e.key);
    return [...entries, { ...entry, dependsOn: [...new Set([...entry.dependsOn, ...creates])] }];
  }
  const merged: OutboxEntry = {
    ...same,
    // The first write's kind stays: an edit folded into a queued create is still a create.
    input: { ...(same.input as object), ...(entry.input as object) },
    // The new write's base: a conflicted edit made again from the latest row must not keep the stale one.
    base: entry.base,
    label: entry.label,
    draft: entry.draft,
    dependsOn: [...new Set([...same.dependsOn, ...entry.dependsOn])],
    status: "pending",
    error: undefined,
    blockedBy: undefined,
    sendKey: newId(),
  };
  return releaseDependents(entries.map((e) => (e.key === same.key ? merged : e)), same.key);
}

/** Entries that failed only because `key` failed go back to waiting (it was fixed and queued again). */
function releaseDependents(entries: OutboxEntry[], key: string): OutboxEntry[] {
  const freed = new Set([key]);
  let list = entries;
  for (let changed = true; changed; ) {
    changed = false;
    list = list.map((e) => {
      if (e.status !== "failed" || !e.blockedBy || !freed.has(e.blockedBy)) return e;
      changed = true;
      freed.add(e.key);
      return { ...e, status: "pending", error: undefined, blockedBy: undefined, sendKey: newId() };
    });
  }
  return list;
}

/**
 * Fails every waiting entry that needs a failed one (a payment on a new
 * account that couldn't be saved), so they're fixed together instead of
 * waiting forever (ADR 0032, item 5; Android does the same).
 */
export function failDependents(entries: OutboxEntry[]): OutboxEntry[] {
  let list = entries;
  for (let changed = true; changed; ) {
    changed = false;
    const failed = new Map(list.filter((e) => e.status === "failed").map((e) => [e.key, e]));
    list = list.map((e) => {
      if (e.status !== "pending") return e;
      const broken = e.dependsOn.map((k) => failed.get(k)).find((d) => d !== undefined);
      if (!broken) return e;
      changed = true;
      return { ...e, status: "failed", error: `Couldn't save: it needs "${broken.label}", which couldn't be saved.`, blockedBy: broken.key };
    });
  }
  return list;
}

/**
 * Whether a failed send is final (the entry shows "Couldn't save, tap to
 * fix"). Only a 4xx is: the API said no to this request. A lost connection,
 * a 408, a 429 or a 5xx can pass, so the entry keeps waiting; a 401 means the
 * person left the sign-in dialog, and the save goes once they're back.
 */
export function isFinalFailure({ network, status, code }: { network: boolean; status: number; code?: string }): boolean {
  if (code === "IDEMPOTENCY_IN_PROGRESS") return false;
  if (network || status === 401 || status === 408 || status === 429) return false;
  return status >= 400 && status < 500;
}

/**
 * The next entry to send for `userId`, oldest first. An entry waits while
 * anything it depends on is still in the list; failed entries wait for the
 * person to fix them.
 */
export function nextToSend(entries: OutboxEntry[], userId: string): OutboxEntry | null {
  const keys = new Set(entries.map((e) => e.key));
  const mine = entries.filter((e) => e.userId === userId).sort((a, b) => a.createdAt - b.createdAt);
  return mine.find((e) => e.status === "pending" && e.dependsOn.every((k) => !keys.has(k))) ?? null;
}

/** Reads a stored list, dropping anything that doesn't look like an entry. A "sending" entry from a closed tab goes back to pending. */
export function parseEntries(raw: string | null): OutboxEntry[] {
  if (!raw) return [];
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((e): e is OutboxEntry => !!e && typeof e === "object" && typeof e.key === "string" && (OUTBOX_KINDS as readonly string[]).includes(e.kind) && typeof e.userId === "string")
      .map((e) => (e.status === "sending" ? { ...e, status: "pending" } : e));
  } catch {
    // A damaged list can't be trusted to send; start clean.
    return [];
  }
}

/**
 * What a save written before the stored list finished loading joins with it:
 * every stored entry the list doesn't already hold (by key) is added back,
 * oldest first. Returns `current` itself when nothing was missing.
 */
export function mergeStored(stored: OutboxEntry[], current: OutboxEntry[]): OutboxEntry[] {
  const have = new Set(current.map((e) => e.key));
  const missing = stored.filter((e) => !have.has(e.key));
  if (!missing.length) return current;
  return [...current, ...missing].sort((a, b) => a.createdAt - b.createdAt);
}

/**
 * After a settings edit went through online (the API's updatedAt is `updatedAt`):
 * queued settings fields that edit set are dropped (it is newer), and what
 * stays is based on the new updatedAt, so the person's own edit doesn't make
 * their queued one a 409. An entry on the wire is left alone.
 */
export function rebaseSettings(entries: OutboxEntry[], updatedAt: number, saved: object): OutboxEntry[] {
  const fields = Object.keys(saved);
  return entries.flatMap((e) => {
    if (e.kind !== "settings.update" || e.status === "sending") return [e];
    const rest = Object.fromEntries(Object.entries((e.input ?? {}) as Record<string, unknown>).filter(([k]) => !fields.includes(k)));
    if (!Object.keys(rest).length) return [];
    const draft = e.draft && typeof e.draft === "object" ? Object.fromEntries(Object.entries(e.draft as Record<string, unknown>).filter(([k]) => !fields.includes(k))) : e.draft;
    return [{ ...e, input: rest, draft, base: updatedAt }];
  });
}
