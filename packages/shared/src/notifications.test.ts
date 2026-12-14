import { describe, expect, it } from "vitest";
import {
  DEFAULT_NOTIFICATION_SETTINGS,
  NOTIFICATION_KINDS,
  NOTIFICATION_LINKS,
  billCopy,
  billKey,
  budgetCopy,
  budgetKey,
  decodeNotificationCursor,
  encodeNotificationCursor,
  localClock,
  notificationDetail,
  recapCopy,
  recapKey,
  reviewCopy,
  reviewKey,
  safeBillName,
  weeklyRecapLink,
} from "./notifications";
import { updateNotificationSettingsSchema } from "./notifications-schemas";

const fmt = (p: number) => `Rs ${p / 100}`;

describe("localClock", () => {
  it("reads date, hour, minute and weekday in the person's zone", () => {
    // 20:00 UTC on Thu 10 Dec 2026: already Fri 11 Dec 01:30 in Kolkata, still Thu 10 Dec 12:00 in Los Angeles.
    const now = new Date("2026-12-10T20:00:00Z");
    expect(localClock("Asia/Kolkata", now)).toEqual({ date: "2026-12-11", hour: 1, minute: 30, weekday: 5 });
    expect(localClock("America/Los_Angeles", now)).toEqual({ date: "2026-12-10", hour: 12, minute: 0, weekday: 4 });
  });

  it("reports midnight as hour 0, not 24", () => {
    expect(localClock("UTC", new Date("2026-12-10T00:05:00Z")).hour).toBe(0);
  });

  it("follows daylight saving: the same UTC time is an hour apart in summer and winter", () => {
    expect(localClock("Europe/London", new Date("2026-07-01T09:00:00Z")).hour).toBe(10);
    expect(localClock("Europe/London", new Date("2026-12-01T09:00:00Z")).hour).toBe(9);
  });

  it("throws for a zone it cannot read", () => {
    expect(() => localClock("Not/AZone")).toThrow();
  });
});

describe("dedupe keys", () => {
  it("name what makes a notification unique", () => {
    expect(billKey("s1", "2026-12-11", "t-1")).toBe("bill:s1:2026-12-11:t-1");
    expect(budgetKey("b1", "2026-12", "near")).toBe("budget:b1:2026-12:near");
    expect(reviewKey("2026-12-10")).toBe("review:2026-12-10");
    expect(recapKey("2026-12-07")).toBe("recap:2026-12-07");
    expect(weeklyRecapLink("2026-12-07")).toBe("/weekly-review?week=2026-12-07");
  });
});

describe("copy", () => {
  it("bill reminders say tomorrow or today", () => {
    expect(billCopy("Rent", "t-1")).toEqual({ title: "Rent is due tomorrow", body: "Tap to add it or skip it." });
    expect(billCopy("Rent", "t0").title).toBe("Rent is due today");
  });

  it("budget near counts the days left in the month", () => {
    expect(budgetCopy("Food", "near", 82, "2026-12-13")).toEqual({ title: "Food budget at 82%", body: "18 days left in December." });
    expect(budgetCopy("Food", "near", 90, "2026-12-30").body).toBe("1 day left in December.");
    expect(budgetCopy("Food", "near", 90, "2026-12-31").body).toBe("Last day of December.");
  });

  it("budget over is blame-free", () => {
    expect(budgetCopy("Food", "over", 120, "2026-12-13")).toEqual({ title: "Food budget is used up", body: "Tap to see where it went." });
  });

  it("review counts payments", () => {
    expect(reviewCopy(1).title).toBe("1 payment to check");
    expect(reviewCopy(3).title).toBe("3 payments to check");
  });

  it("recap compares with the week before, and has no percent without one", () => {
    expect(recapCopy(8800, 10000).body).toBe("Spending was 12% lower than the week before.");
    expect(recapCopy(12000, 10000).body).toBe("Spending was 20% higher than the week before.");
    expect(recapCopy(10000, 10000).body).toBe("Spending was the same as the week before.");
    expect(recapCopy(500, 0).body).toBe("Tap to see where your money went.");
  });

  it("never puts an amount in a title or body", () => {
    const all = [billCopy("Rent", "t0"), budgetCopy("Food", "near", 82, "2026-12-13"), budgetCopy("Food", "over", 120, "2026-12-13"), reviewCopy(2), recapCopy(1500, 1000)];
    for (const c of all) expect(`${c.title} ${c.body}`).not.toMatch(/₹|Rs|\d{4,}/);
  });
});

describe("notificationDetail", () => {
  it("formats the amounts the row carries, through the app's own formatter", () => {
    expect(notificationDetail("bill_due", { amount: 1500000 }, fmt)).toBe("Rs 15000 due");
    expect(notificationDetail("budget_near", { spent: 8200, limit: 10000 }, fmt)).toBe("Rs 18 left of Rs 100");
    expect(notificationDetail("budget_over", { spent: 10650, limit: 10000 }, fmt)).toBe("Over by Rs 6.5 this month");
    expect(notificationDetail("weekly_recap", { spent: 845000 }, fmt)).toBe("You spent Rs 8450");
  });

  it("is null for review, missing data or wrong types", () => {
    expect(notificationDetail("review_digest", { count: 3 }, fmt)).toBeNull();
    expect(notificationDetail("bill_due", null, fmt)).toBeNull();
    expect(notificationDetail("budget_near", { spent: "x", limit: 1 }, fmt)).toBeNull();
  });
});

describe("kinds, links and defaults", () => {
  it("every kind has a route and a default switch", () => {
    for (const k of NOTIFICATION_KINDS) {
      expect(NOTIFICATION_LINKS[k]).toMatch(/^\//);
      expect(DEFAULT_NOTIFICATION_SETTINGS.enabled[k]).toBe(true);
    }
    expect(DEFAULT_NOTIFICATION_SETTINGS).toMatchObject({ showAmounts: false, quietStart: 1320, quietEnd: 480, updatedAt: 0 });
  });
});

describe("cursor", () => {
  it("round-trips and rejects junk", () => {
    const row = { createdAt: 1_700_000_000_000, id: "0195f3a0-0000-7000-8000-000000000001" };
    expect(decodeNotificationCursor(encodeNotificationCursor(row))).toEqual(row);
    expect(decodeNotificationCursor("nope")).toBeNull();
    expect(decodeNotificationCursor("abc|id")).toBeNull();
  });
});

describe("updateNotificationSettingsSchema", () => {
  it("accepts one change and rejects an empty edit, unknown kinds and times outside the day", () => {
    expect(updateNotificationSettingsSchema.safeParse({ showAmounts: true }).success).toBe(true);
    expect(updateNotificationSettingsSchema.safeParse({ enabled: { bill_due: false }, quietStart: 0, quietEnd: 1439 }).success).toBe(true);
    expect(updateNotificationSettingsSchema.safeParse({}).success).toBe(false);
    expect(updateNotificationSettingsSchema.safeParse({ enabled: {} }).success).toBe(false);
    expect(updateNotificationSettingsSchema.safeParse({ enabled: { nope: true } }).success).toBe(false);
    expect(updateNotificationSettingsSchema.safeParse({ quietStart: 1440 }).success).toBe(false);
    expect(updateNotificationSettingsSchema.safeParse({ quietEnd: 1.5 }).success).toBe(false);
  });
});

describe("safeBillName", () => {
  it("removes digit runs of three or more and currency symbols so no amount leaks", () => {
    expect(safeBillName("Rent 15000")).toBe("Rent");
    expect(safeBillName("Paid ₹1,200 to Raj")).toBe("Paid to Raj");
    expect(safeBillName("Phone Rs. 499 card 4242")).toBe("Phone card");
    expect(safeBillName("$ 12.50 lunch")).toBe("lunch");
  });
  it("keeps ordinary names, short numbers and words that contain digits", () => {
    expect(safeBillName("Gym 2")).toBe("Gym 2");
    expect(safeBillName("Wi-Fi 5G plan")).toBe("Wi-Fi 5G plan");
    expect(safeBillName("Rsvp club")).toBe("Rsvp club");
  });
  it("is empty when nothing is left", () => {
    expect(safeBillName("  ₹ 5000  ")).toBe("");
    expect(safeBillName(null)).toBe("");
  });
});
