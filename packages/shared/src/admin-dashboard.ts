import type { NotificationKind, PushNote } from "./notifications";

// The shapes of the admin dashboard, the push queue and the announcement detail and preview (ADR 0021, ADR 0038). The API
// returns exactly these; the web admin imports them. Types and one label table only: no zod, so the web chunk stays light.

/** One day of a series: a UTC date (`YYYY-MM-DD`) and how many. */
export type DayCount = { date: string; count: number };

export type AdminDashboard = {
  people: {
    total: number;
    /** Joined in the last 7 UTC days, today included. */
    newLast7: number;
    /** 30 entries, oldest first, ending today (UTC), zero-filled. */
    signupsLast30: DayCount[];
  };
  push: {
    /** Phones that can be pushed to now: `fcm` endpoints whose session is still valid. */
    devices: number;
    /** People with at least one of those. */
    peopleWithPush: number;
  };
  notifications: {
    /** 14 entries, oldest first, ending today (UTC), zero-filled. `sent`: rows pushed that day (by `pushed_at`); `inboxOnly`: rows made that day that were skipped or failed, so they are in the inbox only, counted the same way as an announcement's `funnel.inboxOnly` (by `created_at`). */
    sentLast14: { date: string; sent: number; inboxOnly: number }[];
    /** Rows still waiting to be pushed (any reason). */
    pending: number;
  };
  unmatched: {
    /** Distinct unreadable-message outlines in `capture_formats`. */
    shapes: number;
    /** Always `[]`: `capture_formats` keeps a running count with first and last seen, not a count per day, so there is nothing to plot. */
    messagesLast14: DayCount[];
  };
  /** The newest app-control change, or null when none was ever made. `by` is null when that account is gone. */
  lastConfigChange: { at: number; by: { id: string; name: string; email: string } | null } | null;
};

/** Why a waiting push has not gone: `due` means nothing holds it, it goes on the next minute run. */
export type QueueReason = "quiet_hours" | "daily_cap" | "retry" | "due";

/**
 * The plain name an automatic alert shows in the admin queue. The queue never shows a row's own title or body (they name the
 * person's bills and budgets); only an announcement shows its title, because an admin wrote it.
 */
export const QUEUE_KIND_LABELS: Record<NotificationKind, string> = {
  bill_due: "Bills due",
  budget_near: "Budget near the limit",
  budget_over: "Budget over",
  review_digest: "Payments to review",
  weekly_recap: "Weekly recap",
  announcement: "Announcement",
};

export type QueueGroup = {
  /** Stable for a group: `<announcement id or kind>:<reason>:<deliverAt>`. */
  key: string;
  kind: NotificationKind;
  /** An announcement's title, or the kind's plain name (`QUEUE_KIND_LABELS`). */
  label: string;
  announcementId: string | null;
  reason: QueueReason;
  /** Distinct people with a waiting row in this group. */
  people: number;
  /** When it may go (Unix ms, to the minute). */
  deliverAt: number;
};

export type AdminQueue = {
  /** The last time any push was sent (Unix ms), or null if none ever was. */
  lastPushAt: number | null;
  /** Waiting rows (pushes, not people) by reason, over the whole queue, not just the groups listed. */
  counts: { quietHours: number; dailyCap: number; retrying: number; dueNow: number };
  /** The earliest future time a held row may go, or null. */
  nextAt: number | null;
  /** Soonest first, at most 50. */
  groups: QueueGroup[];
};

export type AnnouncementPhone = "sent" | "waiting" | "inbox_only";
/** `delivered`: nothing waits and at least one phone got it. `waiting`: nothing sent yet and some wait. `partly`: some sent and some wait. `inbox_only`: nothing waits and no phone got it. */
export type AnnouncementStatus = "delivered" | "waiting" | "inbox_only" | "partly";

export type AnnouncementDetail = {
  announcement: {
    id: string;
    title: string;
    body: string;
    link: string | null;
    audience: "all" | "users";
    urgent: boolean;
    recipients: number;
    createdAt: number;
    createdBy: { id: string; name: string; email: string } | null;
  };
  funnel: { recipients: number; sentToPhone: number; waiting: number; inboxOnly: number; read: number };
  people: AnnouncementPerson[];
  /** Pass as `cursor` for the next 50; null at the end. */
  nextCursor: string | null;
};

export type AnnouncementPerson = {
  userId: string;
  name: string;
  email: string;
  phone: AnnouncementPhone;
  /** Why it is held or was left to the inbox (`push_note`), or null. For a waiting row only `quiet_hours` and `daily_cap` are shown, and only while `deliverAt` is still ahead; `retry` is shown as is; an expired hold reads as due (null). */
  note: PushNote | null;
  pushedAt: number | null;
  readAt: number | null;
  /** When a held row may go (Unix ms): only while `note` is `quiet_hours` or `daily_cap` and that time is still ahead; otherwise null (due now, or retrying). */
  deliverAt: number | null;
};

export type AnnouncementPreview = {
  /** People it would reach: announcements switched on (and, for `users`, ids that exist). */
  recipients: number;
  /** Of those, people with a live phone, who would be pushed to. */
  withPhone: number;
  /** `recipients - withPhone`: the inbox only. */
  inboxOnly: number;
  /** People with a phone who are inside their quiet hours right now (their zone); 0 when urgent. Not exclusive of `overCap`. */
  inQuietHours: number;
  /** People with a phone who already had the daily cap (`DAILY_CAP`) of pushes today (their local day). */
  overCap: number;
  /** People with a phone who get this one now: not in quiet hours (unless urgent) and not over the cap. */
  instant: number;
  /** Of the over-cap people not held by quiet hours, those who get the "N new in Trace" summary now because none went today; the rest wait for tomorrow. */
  summaryOnly: number;
};
