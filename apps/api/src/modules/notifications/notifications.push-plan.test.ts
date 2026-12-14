import type { NotificationKind } from "@trace/shared/notifications";
import { describe, expect, it } from "vitest";
import { DAILY_CAP, type Endpoint, type PendingRow, STALE_MS, inQuietHours, planPush } from "./notifications.push-plan";

// The rules for what a waiting notification does: wait out quiet hours, count against the daily cap, expire.

// 04:00 UTC Friday 11 Dec 2026: 09:30 in Kolkata (a normal hour), 20:00 Thursday in Los Angeles.
const NOW = Date.parse("2026-12-11T04:00:00Z");
const ep = (id: string, over: Partial<Endpoint> = {}): Endpoint => ({ id, token: `tok-${id}`, summaryAt: null, ...over });
const ALL_ON = { bill_due: 1, budget_near: 1, budget_over: 1, review_digest: 1, weekly_recap: 1, announcement: 1 };

let n = 0;
function row(over: Partial<Omit<PendingRow, "endpoints">> & { endpoints?: Endpoint[] } = {}): PendingRow {
  n += 1;
  const { endpoints = [ep("e1")], ...rest } = over;
  return {
    id: `r${n}`, userId: "u1", kind: "budget_near" as NotificationKind, title: "Food budget at 85%", body: "20 days left.", link: "/plan", data: null,
    createdAt: NOW - 60_000, tz: "Asia/Kolkata", qs: 1320, qe: 480, urgent: 0, enabled: ALL_ON, gone: 0, sentAt: null, ...rest, endpoints: JSON.stringify(endpoints),
  };
}

describe("quiet hours", () => {
  it("cross midnight, and an equal start and end means none", () => {
    expect(inQuietHours(23 * 60, 1320, 480)).toBe(true);
    expect(inQuietHours(7 * 60, 1320, 480)).toBe(true);
    expect(inQuietHours(8 * 60, 1320, 480)).toBe(false);
    expect(inQuietHours(12 * 60, 1320, 480)).toBe(false);
    expect(inQuietHours(12 * 60, 600, 600)).toBe(false);
    expect(inQuietHours(13 * 60, 720, 840)).toBe(true);
  });

  it("delays a row to the end of quiet hours in the person's own zone, and never drops it", () => {
    // 04:00 UTC is 23:00 Thursday in New York: quiet until 08:00 there, 9 hours on.
    const plan = planPush([row({ tz: "America/New_York" })], NOW, 20);
    expect(plan.deliveries).toEqual([]);
    expect(plan.skip).toEqual([]);
    expect(plan.delay).toEqual([{ id: `r${n}`, deliverAfter: NOW + 9 * 3_600_000, note: "quiet_hours" }]);
  });
});

describe("urgent announcements", () => {
  it("ignore quiet hours, and still count against the daily cap", () => {
    const urgent = row({ tz: "America/New_York", urgent: 1 });
    expect(planPush([urgent], NOW, 20).deliveries.map((d) => d.rowId)).toEqual([urgent.id]);
    const capped = Array.from({ length: 5 }, () => row({ tz: "America/New_York", urgent: 1 }));
    expect(planPush(capped, NOW, 20).deliveries.filter((d) => d.rowId)).toHaveLength(DAILY_CAP);
  });

  it("do not ignore a switched-off kind", () => {
    const off = row({ urgent: 1, kind: "announcement", enabled: { ...ALL_ON, announcement: 0 } });
    expect(planPush([off], NOW, 20).skip).toEqual([off.id]);
  });
});

describe("the daily cap", () => {
  it("sends the first four of a local day and adds one summary that covers the rest (they are not skipped yet)", () => {
    const rows = Array.from({ length: 6 }, () => row());
    const plan = planPush(rows, NOW, 20);
    expect(plan.deliveries.filter((d) => d.rowId)).toHaveLength(DAILY_CAP);
    expect(plan.skip).toEqual([]);
    const summary = plan.deliveries.find((d) => d.rowId === null);
    expect(summary?.message).toMatchObject({ kind: "summary", title: "2 new in Trace", link: "/notifications" });
    expect(summary?.covers).toEqual([rows[4]?.id, rows[5]?.id]);
  });

  it("counts what was already sent today in the person's zone, not yesterday's", () => {
    const today = NOW - 60 * 60_000; // 08:30 in Kolkata today
    const yesterday = NOW - 20 * 3_600_000;
    const sentAt = [today, today, today, yesterday, yesterday].join(",");
    const plan = planPush([row({ sentAt }), row({ sentAt })], NOW, 20);
    expect(plan.deliveries.filter((d) => d.rowId)).toHaveLength(1);
    expect(plan.deliveries.find((d) => d.rowId === null)?.covers).toHaveLength(1);
  });

  it("sends no second summary on the same local day, and leaves the rows past the cap pending", () => {
    const rows = Array.from({ length: 5 }, () => row({ endpoints: [ep("e1", { summaryAt: NOW - 3_600_000 })] }));
    const plan = planPush(rows, NOW, 20);
    expect(plan.deliveries.some((d) => d.rowId === null)).toBe(false);
    expect(plan.skip).toEqual([]);
    // The one over the cap waits for the next local day: 00:00 Saturday in Kolkata, which is 18:30 UTC Friday (quiet hours end at 08:00, but midnight is quiet, so 08:00).
    expect(plan.delay).toEqual([{ id: rows[4]?.id, deliverAfter: Date.parse("2026-12-11T18:30:00Z") + 8 * 3_600_000, note: "daily_cap" }]);
  });
});

describe("expiry and skips", () => {
  it("skips a row older than two days, a bill whose due day has passed, and a switched-off kind", () => {
    const old = row({ createdAt: NOW - STALE_MS - 1 });
    const bill = row({ kind: "bill_due", data: JSON.stringify({ dueDate: "2026-12-10" }) });
    const billToday = row({ kind: "bill_due", data: JSON.stringify({ dueDate: "2026-12-11" }) });
    const off = row({ enabled: { ...ALL_ON, budget_near: 0 } });
    const plan = planPush([old, bill, billToday, off], NOW, 20);
    expect(plan.skip).toEqual([old.id, bill.id, off.id]);
    // Stale and past-due say so; a switched-off kind has no reason to show.
    expect(plan.notes).toEqual({ [old.id]: "stale", [bill.id]: "stale" });
    expect(plan.deliveries.map((d) => d.rowId)).toEqual([billToday.id]);
  });

  it("skips a row the person already read or deleted", () => {
    const r = row({ gone: 1 });
    const plan = planPush([r], NOW, 20);
    expect(plan.skip).toEqual([r.id]);
    expect(plan.notes).toEqual({});
  });

  it("skips a row when the person has no device", () => {
    const r = row({ endpoints: [] });
    const plan = planPush([r], NOW, 20);
    expect(plan.skip).toEqual([r.id]);
    expect(plan.notes).toEqual({ [r.id]: "no_device" });
  });

  it("leaves a row pending when the send budget cannot cover its devices", () => {
    const r = row({ endpoints: [ep("a"), ep("b"), ep("c")] });
    const plan = planPush([r], NOW, 2);
    expect(plan).toEqual({ deliveries: [], skip: [], notes: {}, delay: [] });
  });

  it("sends one message per device, and uses an unreadable zone as UTC", () => {
    const plan = planPush([row({ tz: "Not/AZone", qs: 0, qe: 0, endpoints: [ep("a"), ep("b")] })], NOW, 20);
    expect(plan.deliveries[0]?.endpoints.map((e) => e.id)).toEqual(["a", "b"]);
  });
});
