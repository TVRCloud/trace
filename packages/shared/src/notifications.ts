import { daysInMonth, weekday } from "./dates";
import type { Paise } from "./money";
import { weekChange } from "./weekly-review";

export type { ListNotificationsQuery, UpdateNotificationSettingsInput } from "./notifications-schemas";

// Notifications (ADR 0038, release 1: the inbox). Pure rules the server's cron and the apps share: the kinds, their
// switches and routes, dedupe keys, the plain-language copy, and the person's local clock. No zod here (the web's
// entry chunk imports this file); the request shapes are in notifications-schemas.ts.

export const NOTIFICATION_KINDS = ["bill_due", "budget_near", "budget_over", "review_digest", "weekly_recap", "announcement"] as const;
export type NotificationKind = (typeof NOTIFICATION_KINDS)[number];

/**
 * The routes an admin announcement may open when tapped, with the plain label the admin picks by. Fixed list: the apps
 * only know these screens (an unknown route opens Overview).
 */
export const ANNOUNCEMENT_LINKS = [
  { route: "/", label: "Home" },
  { route: "/transactions", label: "Transactions" },
  { route: "/plan", label: "Plan" },
  { route: "/accounts", label: "Accounts" },
  { route: "/review", label: "Review" },
  { route: "/recurring", label: "Bills" },
  { route: "/weekly-review", label: "Weekly recap" },
  { route: "/notifications", label: "Inbox" },
  { route: "/settings", label: "Settings" },
] as const;
export const ANNOUNCEMENT_ROUTES = ANNOUNCEMENT_LINKS.map((l) => l.route);

/** The app route a tap on each kind opens. Clients map it to their own screen (an unknown route opens Overview). */
export const NOTIFICATION_LINKS: Record<NotificationKind, string> = {
  bill_due: "/recurring",
  budget_near: "/plan",
  budget_over: "/plan",
  review_digest: "/review",
  weekly_recap: "/weekly-review",
  // An announcement carries its own link (ANNOUNCEMENT_LINKS), or this one.
  announcement: "/notifications",
};

/** The link of a weekly recap row: the Weekly recap screen at the week the recap is about (`from`, its first day). */
export const weeklyRecapLink = (from: string) => `${NOTIFICATION_LINKS.weekly_recap}?week=${from}`;

const REAL_DATE = /^\d{4}-\d{2}-\d{2}$/;
const isRealDate = (d: string) => {
  if (!REAL_DATE.test(d)) return false;
  const t = new Date(`${d}T00:00:00Z`).getTime();
  return !Number.isNaN(t) && new Date(t).toISOString().slice(0, 10) === d;
};

/**
 * An app link as { path, week? }. The only query an app link may carry is `?week=YYYY-MM-DD` (a real date) on
 * /weekly-review; any other query, an invalid or repeated week, or a week on another path is dropped. Pinned for the
 * Android app by notifications-golden.json (`links`).
 */
export function parseAppLink(link: string): { path: string; week?: string } {
  const q = link.indexOf("?");
  if (q < 0) return { path: link };
  const path = link.slice(0, q);
  const query = link.slice(q + 1);
  if (path === NOTIFICATION_LINKS.weekly_recap && query.startsWith("week=")) {
    const week = query.slice(5);
    if (isRealDate(week)) return { path, week };
  }
  return { path };
}

/** Local hour (0-23) from which each kind is made. The cron runs at :15 and :45, so "09:00" lands at 09:15. */
export const NOTIFY_HOUR = { bill: 9, review: 20, recap: 9 } as const;

/** Read (or deleted) rows older than this are removed. */
export const NOTIFICATION_KEEP_DAYS = 90;
/** Unread rows older than this are removed. */
export const NOTIFICATION_KEEP_UNREAD_DAYS = 180;
export const NOTIFICATION_PAGE_SIZE = 30;

/** Quiet hours as minutes after midnight, in the person's time zone. Used by push (release 2); the inbox ignores them. */
export const QUIET_START_DEFAULT = 22 * 60;
export const QUIET_END_DEFAULT = 8 * 60;

/** Pushes one person gets per local day; later rows are held to the next day or folded into one summary. */
export const DAILY_CAP = 4;

/** Where a row is in the push queue. `failed`: FCM refused it for good. */
export const PUSH_STATES = ["pending", "sent", "skipped", "failed"] as const;
export type PushState = (typeof PUSH_STATES)[number];

/**
 * Why the send step is holding a row, or why it gave up on one (`notifications.push_note`; null when there is nothing to say,
 * and cleared on `sent`). `quiet_hours`, `daily_cap` and `retry` go with a row that is still pending; `no_device`, `stale` and
 * `summarised` (past the daily cap, folded into a "N new in Trace" summary that reached a device) with a skipped one.
 */
export const PUSH_NOTES = ["quiet_hours", "daily_cap", "retry", "no_device", "stale", "summarised"] as const;
export type PushNote = (typeof PUSH_NOTES)[number];

/** Error code of POST /api/notifications/test when the server has no FCM credentials. */
export const PUSH_NOT_CONFIGURED = "PUSH_NOT_CONFIGURED";
/** Error code of POST /api/notifications/test when Google's push service could not be reached or refused the server's credentials. */
export const PUSH_UNAVAILABLE = "PUSH_UNAVAILABLE";

export type NotificationData = Record<string, unknown>;

/** One inbox row as the API returns it. `title` and `body` never hold amounts; `data` holds the numbers (paise). */
export type Notification = {
  id: string;
  kind: NotificationKind;
  title: string;
  body: string;
  link: string;
  data: NotificationData | null;
  createdAt: number;
  /** Unix ms when it was read, or null while unread. */
  readAt: number | null;
};

export type NotificationPage = { items: Notification[]; nextCursor: string | null };

export type NotificationSettings = {
  /** One switch per kind; a switched-off kind is not made. */
  enabled: Record<NotificationKind, boolean>;
  quietStart: number;
  quietEnd: number;
  /** Whether a push may show amounts (release 2). The inbox always can. */
  showAmounts: boolean;
  /** Unix ms of the last change, 0 until the first save: send it as X-Base-Updated-At on the next edit. */
  updatedAt: number;
};

export const DEFAULT_NOTIFICATION_SETTINGS: NotificationSettings = {
  enabled: { bill_due: true, budget_near: true, budget_over: true, review_digest: true, weekly_recap: true, announcement: true },
  quietStart: QUIET_START_DEFAULT,
  quietEnd: QUIET_END_DEFAULT,
  showAmounts: false,
  updatedAt: 0,
};

// ---------------------------------------------------------------- local clock

export type LocalClock = { date: string; hour: number; minute: number; weekday: number };

const clocks = new Map<string, Intl.DateTimeFormat>();

/** The date, hour, minute and weekday (0 Sunday) in a time zone. Throws for a zone the runtime cannot read. */
export function localClock(timeZone: string, now = new Date()): LocalClock {
  let format = clocks.get(timeZone);
  if (!format) {
    format = new Intl.DateTimeFormat("en-CA", { timeZone, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" });
    clocks.set(timeZone, format);
  }
  const part = Object.fromEntries(format.formatToParts(now).map((p) => [p.type, p.value]));
  const date = `${part.year}-${part.month}-${part.day}`;
  return { date, hour: Number(part.hour), minute: Number(part.minute), weekday: weekday(date) };
}

// ---------------------------------------------------------------- dedupe keys

/** `when`: "t-1" the day before it is due, "t0" on the due day. */
export type BillWhen = "t-1" | "t0";
export const billKey = (seriesId: string, dueDate: string, when: BillWhen) => `bill:${seriesId}:${dueDate}:${when}`;
export const budgetKey = (budgetId: string, month: string, level: "near" | "over") => `budget:${budgetId}:${month}:${level}`;
export const reviewKey = (localDate: string) => `review:${localDate}`;
export const recapKey = (weekStart: string) => `recap:${weekStart}`;

// ---------------------------------------------------------------- copy (plain, no blame, no amounts)

export type Copy = { title: string; body: string };

/**
 * The name a bill's title may show, from free text (payee, note): digit runs of three or more (an amount, a card or
 * account number, "1,200") and currency symbols are removed so no amount leaks into a title that may reach a lock
 * screen. Empty when nothing is left.
 */
export function safeBillName(text: string | null | undefined): string {
  return (text ?? "")
    .replace(/\d(?:[,.]?\d){2,}/g, " ")
    .replace(/[₹$€£¥]|\b(?:rs|inr)\b\.?/gi, " ")
    .replace(/\s+/g, " ")
    .trim();
}

export function billCopy(name: string, when: BillWhen): Copy {
  return when === "t-1"
    ? { title: `${name} is due tomorrow`, body: "Tap to add it or skip it." }
    : { title: `${name} is due today`, body: "Not added yet. Tap to add it or skip it." };
}

const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

/** `today` is the person's local date; "18 days left in December", "Last day of December". */
export function budgetCopy(name: string, level: "near" | "over", percent: number, today: string): Copy {
  if (level === "over") return { title: `${name} budget is used up`, body: "Tap to see where it went." };
  const left = daysInMonth(today) - Number(today.slice(8, 10));
  const month = MONTHS[Number(today.slice(5, 7)) - 1] ?? "";
  return { title: `${name} budget at ${percent}%`, body: left <= 0 ? `Last day of ${month}.` : `${left} ${left === 1 ? "day" : "days"} left in ${month}.` };
}

export function reviewCopy(count: number): Copy {
  return { title: `${count} ${count === 1 ? "payment" : "payments"} to check`, body: "Trace wasn't sure about these." };
}

export function recapCopy(spent: Paise, previousSpent: Paise): Copy {
  const { direction, amount } = weekChange(spent, previousSpent);
  const title = "Your week in Trace";
  if (previousSpent <= 0 || direction === "none") return { title, body: "Tap to see where your money went." };
  const percent = Math.round((amount / previousSpent) * 100);
  if (direction === "same" || percent === 0) return { title, body: "Spending was the same as the week before." };
  return { title, body: `Spending was ${percent}% ${direction === "less" ? "lower" : "higher"} than the week before.` };
}

/**
 * The second line with amounts, for the inbox only (the app formats the paise, so Hide balance applies); null when the
 * kind has none or `data` is not what the cron wrote. Push never uses it unless "Show amounts" is on.
 */
export function notificationDetail(kind: NotificationKind, data: NotificationData | null, format: (paise: Paise) => string): string | null {
  const n = (key: string) => (typeof data?.[key] === "number" ? (data[key] as number) : null);
  if (kind === "bill_due") {
    const amount = n("amount");
    return amount === null ? null : `${format(amount)} due`;
  }
  if (kind === "budget_near" || kind === "budget_over") {
    const spent = n("spent");
    const limit = n("limit");
    if (spent === null || limit === null) return null;
    return kind === "budget_over" ? `Over by ${format(Math.max(spent - limit, 0))} this month` : `${format(Math.max(limit - spent, 0))} left of ${format(limit)}`;
  }
  if (kind === "weekly_recap") {
    const spent = n("spent");
    return spent === null ? null : `You spent ${format(spent)}`;
  }
  return null;
}

/** Keyset cursor for the inbox, newest first: the last row's time and id. */
export function encodeNotificationCursor(row: { createdAt: number; id: string }): string {
  return `${row.createdAt}|${row.id}`;
}

export function decodeNotificationCursor(cursor: string): { createdAt: number; id: string } | null {
  const [at, id] = cursor.split("|");
  const createdAt = Number(at);
  if (!id || !Number.isSafeInteger(createdAt) || createdAt < 0) return null;
  return { createdAt, id };
}
