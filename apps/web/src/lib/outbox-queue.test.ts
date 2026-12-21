import { describe, expect, it } from "vitest";
import { type OutboxEntry, addEntry, dependenciesOf, failDependents, isFinalFailure, mergeStored, nextToSend, parseEntries, rebaseSettings } from "./outbox-queue";

const entry = (over: Partial<OutboxEntry>): OutboxEntry => ({
  key: "k1",
  kind: "transaction.create",
  entityId: "t1",
  input: {},
  label: "x",
  draft: null,
  dependsOn: [],
  userId: "u1",
  createdAt: 1,
  status: "pending",
  ...over,
});

describe("dependenciesOf", () => {
  it("waits for a queued account the payment points at", () => {
    const account = entry({ key: "a", kind: "account.create", entityId: "acc-new" });
    expect(dependenciesOf([account], { accountId: "acc-new", amount: 100 }, "t9")).toEqual(["a"]);
  });

  it("ignores rows that already exist and queued edits", () => {
    const edit = entry({ key: "e", kind: "account.update", entityId: "acc-1" });
    expect(dependenciesOf([edit], { accountId: "acc-1" }, "t9")).toEqual([]);
  });
});

describe("addEntry", () => {
  it("folds an edit of a queued create into the create", () => {
    const create = entry({ key: "c", input: { id: "t1", amount: 100 } });
    const next = addEntry([create], entry({ key: "u", kind: "transaction.update", input: { amount: 250 } }));
    expect(next).toHaveLength(1);
    expect(next[0]).toMatchObject({ key: "c", kind: "transaction.create", input: { id: "t1", amount: 250 } });
  });

  it("keeps one settings write per person", () => {
    const first = entry({ key: "s1", kind: "settings.update", entityId: null, input: { weekStart: 1 } });
    const next = addEntry([first], entry({ key: "s2", kind: "settings.update", entityId: null, input: { timeZone: "Asia/Kolkata" } }));
    expect(next).toEqual([expect.objectContaining({ key: "s1", input: { weekStart: 1, timeZone: "Asia/Kolkata" } })]);
  });

  it("queues a second settings change behind one being sent, so neither is lost", () => {
    const sending = entry({ key: "s1", kind: "settings.update", entityId: null, input: { weekStart: 1 }, status: "sending" });
    const next = addEntry([sending], entry({ key: "s2", kind: "settings.update", entityId: null, input: { timeZone: "Asia/Kolkata" } }));
    expect(next).toHaveLength(2);
    expect(next[0]).toEqual(sending);
    expect(next[1]).toMatchObject({ key: "s2", input: { timeZone: "Asia/Kolkata" }, status: "pending" });
  });

  it("queues an edit behind its create being sent, and makes it wait for that create", () => {
    const sending = entry({ key: "c", input: { id: "t1", amount: 100 }, status: "sending" });
    const next = addEntry([sending], entry({ key: "u", kind: "transaction.update", input: { amount: 250 } }));
    expect(next).toHaveLength(2);
    expect(next[0]).toEqual(sending);
    expect(next[1]).toMatchObject({ key: "u", kind: "transaction.update", dependsOn: ["c"] });
  });

  it("renews the Idempotency-Key when a write folds in, and keeps it otherwise", () => {
    const queued = entry({ key: "c", kind: "transaction.create", entityId: "t7", sendKey: "first" });
    const [folded] = addEntry([queued], entry({ key: "d", kind: "transaction.update", entityId: "t7", input: { note: "x" } }));
    expect(folded!.sendKey).toBeTruthy();
    expect(folded!.sendKey).not.toBe("first");
    expect(parseEntries(JSON.stringify([{ ...queued, status: "sending" }]))[0]!.sendKey).toBe("first");
  });

  it("renews the key of an entry released after a failure, so a kept 4xx answer is not replayed", () => {
    const account = entry({ key: "a", kind: "account.create", entityId: "acc-new", status: "pending" });
    const payment = entry({ key: "p", status: "failed", blockedBy: "a", sendKey: "old" });
    const released = addEntry([payment, { ...account, status: "failed" }], entry({ key: "a2", kind: "account.create", entityId: "acc-new", input: { name: "x" } }));
    expect(released.find((e) => e.key === "p")!.sendKey).not.toBe("old");
  });

  it("takes the new write's base when a failed edit is saved again", () => {
    const failed = entry({ key: "e", kind: "transaction.update", input: { amount: 100 }, base: 1000, status: "failed", error: "Changed on another device." });
    const next = addEntry([failed], entry({ key: "e2", kind: "transaction.update", input: { amount: 300 }, base: 2000 }));
    expect(next).toEqual([expect.objectContaining({ key: "e", base: 2000, status: "pending", error: undefined, input: { amount: 300 } })]);
  });

  it("puts entries that failed with a fixed one back to waiting", () => {
    const account = entry({ key: "a", kind: "account.create", entityId: "acc", status: "failed", error: "Name is taken." });
    const payment = entry({ key: "p", entityId: "t2", dependsOn: ["a"], status: "failed", error: "needs", blockedBy: "a" });
    const refund = entry({ key: "r", entityId: "t3", dependsOn: ["p"], status: "failed", error: "needs", blockedBy: "p" });
    const next = addEntry([account, payment, refund], entry({ key: "a2", kind: "account.update", entityId: "acc", input: { name: "Cash 2" } }));
    expect(next.map((e) => e.status)).toEqual(["pending", "pending", "pending"]);
    expect(next[1]?.blockedBy).toBeUndefined();
  });

  it("adds writes to other rows", () => {
    expect(addEntry([entry({})], entry({ key: "k2", entityId: "t2" }))).toHaveLength(2);
  });
});

describe("nextToSend", () => {
  it("sends the oldest first", () => {
    const list = [entry({ key: "b", createdAt: 2, entityId: "t2" }), entry({ key: "a", createdAt: 1 })];
    expect(nextToSend(list, "u1")?.key).toBe("a");
  });

  it("holds a payment until its account is sent", () => {
    const account = entry({ key: "a", kind: "account.create", entityId: "acc", createdAt: 1, status: "failed" });
    const payment = entry({ key: "p", createdAt: 2, dependsOn: ["a"] });
    expect(nextToSend([account, payment], "u1")).toBeNull();
    expect(nextToSend([payment], "u1")?.key).toBe("p");
  });

  it("never sends another person's writes", () => {
    expect(nextToSend([entry({ userId: "u2" })], "u1")).toBeNull();
  });
});

describe("parseEntries", () => {
  it("survives junk and puts interrupted sends back to pending", () => {
    expect(parseEntries("not json")).toEqual([]);
    expect(parseEntries(JSON.stringify([{ nope: 1 }]))).toEqual([]);
    expect(parseEntries(JSON.stringify([entry({ status: "sending" })]))[0]?.status).toBe("pending");
  });
});

describe("failDependents", () => {
  it("fails what waits on a failed entry, all the way down, and says why", () => {
    const account = entry({ key: "a", kind: "account.create", entityId: "acc", label: "HDFC", status: "failed" });
    const payment = entry({ key: "p", entityId: "t2", label: "₹249 · Swiggy", dependsOn: ["a"] });
    const later = entry({ key: "l", entityId: "t3", dependsOn: ["p"] });
    const free = entry({ key: "f", entityId: "t4" });
    const next = failDependents([account, payment, later, free]);
    expect(next[1]).toMatchObject({ status: "failed", blockedBy: "a", error: `Couldn't save: it needs "HDFC", which couldn't be saved.` });
    expect(next[2]).toMatchObject({ status: "failed", blockedBy: "p" });
    expect(next[3]?.status).toBe("pending");
  });

  it("leaves entries whose dependencies are still waiting", () => {
    const list = [entry({ key: "a", kind: "account.create", entityId: "acc" }), entry({ key: "p", entityId: "t2", dependsOn: ["a"] })];
    expect(failDependents(list)).toEqual(list);
  });
});

describe("isFinalFailure", () => {
  it("fails only on a 4xx the API meant", () => {
    expect(isFinalFailure({ network: false, status: 400 })).toBe(true);
    expect(isFinalFailure({ network: false, status: 404 })).toBe(true);
    expect(isFinalFailure({ network: false, status: 409 })).toBe(true);
  });

  it("keeps waiting while the first try of the same key still runs", () => {
    expect(isFinalFailure({ network: false, status: 503, code: "IDEMPOTENCY_IN_PROGRESS" })).toBe(false);
    expect(isFinalFailure({ network: false, status: 409, code: "CONFLICT" })).toBe(true);
  });

  it("keeps waiting on a lost connection, 401, 408, 429 and 5xx", () => {
    expect(isFinalFailure({ network: true, status: 0 })).toBe(false);
    expect(isFinalFailure({ network: false, status: 401 })).toBe(false);
    expect(isFinalFailure({ network: false, status: 408 })).toBe(false);
    expect(isFinalFailure({ network: false, status: 429 })).toBe(false);
    expect(isFinalFailure({ network: false, status: 500 })).toBe(false);
    expect(isFinalFailure({ network: false, status: 503 })).toBe(false);
  });
});

describe("mergeStored", () => {
  it("adds stored entries the list lacks, oldest first, and keeps the list when nothing is missing", () => {
    const a = entry({ key: "a", createdAt: 1 });
    const b = entry({ key: "b", createdAt: 2 });
    expect(mergeStored([a], [b]).map((e) => e.key)).toEqual(["a", "b"]);
    const current = [a, b];
    expect(mergeStored([a], current)).toBe(current);
  });
});

describe("rebaseSettings", () => {
  const queued = entry({ key: "s", kind: "settings.update", entityId: null, input: { weekStart: 1, timeZone: "Asia/Kolkata" }, draft: { weekStart: 1, timeZone: "Asia/Kolkata" }, base: 5 });

  it("drops superseded fields and rebases the rest", () => {
    const [next] = rebaseSettings([queued], 9, { weekStart: 0 });
    expect(next).toMatchObject({ input: { timeZone: "Asia/Kolkata" }, draft: { timeZone: "Asia/Kolkata" }, base: 9 });
  });

  it("drops an entry that is fully superseded and leaves one on the wire", () => {
    expect(rebaseSettings([queued], 9, { weekStart: 0, timeZone: "UTC" })).toEqual([]);
    const sending = { ...queued, status: "sending" as const };
    expect(rebaseSettings([sending], 9, { weekStart: 0 })).toEqual([sending]);
  });
});
