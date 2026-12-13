import type { Notification } from "@trace/shared/notifications";
import { describe, expect, it } from "vitest";
import { type Inbox, anyUnread, withAllRead, withRead, withoutRow } from "./inbox-cache";

const row = (id: string, readAt: number | null = null): Notification => ({ id, kind: "bill_due", title: id, body: "", link: "/recurring", data: null, createdAt: 1, readAt });
const inbox = (): Inbox => ({ pages: [{ items: [row("a"), row("b", 5)], nextCursor: "x" }, { items: [row("c")], nextCursor: null }], pageParams: ["", "x"] });

describe("inbox cache", () => {
  it("marks one row read and leaves a read row's time alone", () => {
    const next = withRead(inbox(), "a", 9);
    expect(next.pages[0]?.items[0]?.readAt).toBe(9);
    expect(withRead(inbox(), "b", 9).pages[0]?.items[1]?.readAt).toBe(5);
  });
  it("marks every loaded row read across pages", () => {
    const next = withAllRead(inbox(), 9);
    expect(next.pages.flatMap((p) => p.items.map((n) => n.readAt))).toEqual([9, 5, 9]);
    expect(anyUnread(next)).toBe(false);
  });
  it("removes a row from its page and keeps the paging", () => {
    const next = withoutRow(inbox(), "c");
    expect(next.pages[1]?.items).toEqual([]);
    expect(next.pages[0]?.nextCursor).toBe("x");
    expect(next.pageParams).toEqual(["", "x"]);
  });
  it("sees unread rows", () => {
    expect(anyUnread(inbox())).toBe(true);
  });
});
