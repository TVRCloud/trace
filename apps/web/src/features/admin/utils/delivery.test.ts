import { describe, expect, it } from "vitest";
import { noteText, funnelSegments, lastPushText, phoneStatus, previewSentences, queueKindLabel, readText, reasonLabel, statusLabel, timeText } from "./delivery";

const at = (h: number, m = 0) => new Date(2026, 11, 14, h, m).getTime();

describe("statuses", () => {
  it("words every announcement status", () => {
    expect(statusLabel("delivered")).toEqual({ label: "Delivered", tone: "ok" });
    expect(statusLabel("partly").label).toBe("Partly delivered");
    expect(statusLabel("inbox_only").tone).toBe("quiet");
  });
  it("gives a person's phone status with its reason", () => {
    const now = at(23);
    expect(phoneStatus({ phone: "waiting", note: "quiet_hours" as const, pushedAt: null, deliverAt: at(23) + 9 * 3_600_000 }, now).label).toBe("Waiting: quiet hours until tomorrow, 08:00");
    expect(phoneStatus({ phone: "waiting", note: "quiet_hours" as const, pushedAt: null, deliverAt: at(23) + 2 * 3_600_000 }, at(23)).label).toBe("Waiting: quiet hours until tomorrow, 01:00");
    expect(phoneStatus({ phone: "waiting", note: "retry" as const, pushedAt: null, deliverAt: null }, now).label).toBe("Waiting: retrying");
    expect(phoneStatus({ phone: "waiting", note: null, pushedAt: null, deliverAt: null }, now).label).toBe("Waiting: going out now");
    expect(phoneStatus({ phone: "inbox_only", note: "stale" as const, pushedAt: null, deliverAt: null }, now).label).toBe("Inbox only: too old to send");
    expect(phoneStatus({ phone: "inbox_only", note: "summarised" as const, pushedAt: null, deliverAt: null }, now).label).toBe("Got a summary push");
    expect(phoneStatus({ phone: "sent", note: null, pushedAt: at(9, 14), deliverAt: null }, at(10)).label).toBe("Sent 09:14");
    expect(phoneStatus({ phone: "inbox_only", note: "no_device" as const, pushedAt: null, deliverAt: null }, now).label).toBe("Inbox only: no phone set up");
      });
  it("words every push note", () => {
    expect(noteText("daily_cap")).toBe("daily limit");
    expect(noteText("stale")).toBe("too old to send");
    expect(noteText(null)).toBeNull();
  });
  it("adds the day for times further out", () => {
    expect(timeText(at(8), at(9))).toBe("08:00");
    expect(timeText(at(8) - 86_400_000, at(9))).toBe("yesterday, 08:00");
    expect(timeText(at(8) + 86_400_000, at(9))).toBe("tomorrow, 08:00");
    expect(timeText(at(8) + 3 * 86_400_000, at(9))).toContain("17 Dec");
  });
});

describe("funnel", () => {
  const funnel = { recipients: 8, sentToPhone: 4, waiting: 2, inboxOnly: 2, read: 3 };
  it("splits the bar by share", () => {
    const parts = funnelSegments(funnel);
    expect(parts.map((p) => p.share)).toEqual([0.5, 0.25, 0.25]);
    expect(funnelSegments({ ...funnel, recipients: 0, sentToPhone: 0, waiting: 0, inboxOnly: 0 }).every((p) => p.share === 0)).toBe(true);
  });
  it("words the read share", () => {
    expect(readText(funnel)).toBe("38%");
    expect(readText({ ...funnel, recipients: 0 })).toBe("0%");
  });
});

describe("previewSentences", () => {
  const preview = { recipients: 12, withPhone: 9, inboxOnly: 3, inQuietHours: 4, overCap: 3, instant: 2, summaryOnly: 1 };
  it("says what happens to each group", () => {
    expect(previewSentences(preview, false)).toEqual([
      "12 people get it in their inbox now.",
      "2 people get it on their phone within a minute.",
      "4 people are in quiet hours and get it when their quiet hours end.",
      "1 person already had 4 today: they get one summary push now.",
      "2 people already had 4 today: they get it tomorrow.",
      "3 people have no phone set up, so only see it in the inbox.",
    ]);
  });
  it("says a few minutes for a big batch", () => {
    expect(previewSentences({ ...preview, instant: 21 }, false)[1]).toBe("21 people get it on their phone within a few minutes.");
  });
  it("leaves out quiet hours when urgent", () => {
    expect(previewSentences({ ...preview, inQuietHours: 0 }, true).some((l) => l.includes("quiet hours"))).toBe(false);
    expect(previewSentences(preview, true).some((l) => l.includes("quiet hours"))).toBe(false);
  });
  it("says so when no one gets it", () => {
    expect(previewSentences({ recipients: 0, withPhone: 0, inboxOnly: 0, inQuietHours: 0, overCap: 0, instant: 0, summaryOnly: 0 }, false)).toHaveLength(1);
  });
});

describe("queue wording", () => {
  it("labels reasons and kinds", () => {
    expect(reasonLabel("quiet_hours").label).toBe("Quiet hours");
    expect(reasonLabel("daily_cap").label).toBe("Over today's limit");
    expect(queueKindLabel("announcement")).toBe("Admin message");
    expect(queueKindLabel("bill_due")).toBe("Automatic");
  });
  it("words the last push", () => {
    expect(lastPushText(null, 1000)).toBe("No push sent yet");
    expect(lastPushText(1000, 1000 + 30_000)).toBe("Last push sent just now");
    expect(lastPushText(0, 5 * 60_000)).toBe("Last push sent 5 min ago");
    expect(lastPushText(0, 3 * 3_600_000)).toBe("Last push sent 3 h ago");
  });
});
