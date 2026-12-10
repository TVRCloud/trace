import { describe, expect, it } from "vitest";
import { type OutboxEntry, addEntry, dependenciesOf, nextToSend, parseEntries } from "./outbox-queue";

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
