import type { NotificationKind } from "@trace/shared/notifications";

/** The Settings switches, in the order the inbox lists them (ADR 0038). Quiet hours and Show amounts come with push. */
export const NOTIFICATION_SWITCHES: { kind: NotificationKind; label: string; hint: string }[] = [
  { kind: "bill_due", label: "Bills due", hint: "The day before and on the day a bill is due." },
  { kind: "budget_near", label: "Budget near its limit", hint: "When a budget reaches its warning percent." },
  { kind: "budget_over", label: "Budget used up", hint: "When you go over a budget." },
  { kind: "review_digest", label: "Payments to review", hint: "At 8 pm, when payments wait in Review." },
  { kind: "weekly_recap", label: "Weekly recap", hint: "On the first day of your week." },
  { kind: "announcement", label: "Messages from Trace", hint: "News and notices from the Trace team." },
];

export const NOTIFICATION_CHANGED_TEXT = "Changed on another device. Showing the latest.";
