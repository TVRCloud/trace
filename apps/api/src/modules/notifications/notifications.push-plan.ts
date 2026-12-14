import { DAILY_CAP, type NotificationKind, type PushNote, localClock } from "@trace/shared/notifications";
import type { PushMessage } from "../../lib/push/send";

// What to do with each notification that is waiting to be pushed (ADR 0038, release 2). Pure: no D1, no fetch, so the
// rules are tested by themselves. The sender (notifications.push.ts) reads the rows, runs this, sends, and writes back.

export { DAILY_CAP };
/** A row still waiting after this long is skipped: a late push is worse than none. */
export const STALE_MS = 2 * 86_400_000;
const MINUTE = 60_000;

export type Endpoint = { id: string; token: string; summaryAt: number | null };

/** One row of the sender's query: the notification, its owner's zone and quiet hours, switches, devices, and pushes sent lately. */
export type PendingRow = {
  id: string;
  userId: string;
  kind: NotificationKind;
  title: string;
  body: string;
  link: string;
  data: string | null;
  createdAt: number;
  tz: string;
  qs: number;
  qe: number;
  /** 1 for an urgent announcement: it ignores quiet hours (the switch and the daily cap still apply). */
  urgent: number;
  /** One 0/1 flag per kind (the person's switches; 1 when they have saved none). */
  enabled: Record<NotificationKind, number>;
  /** 1 when the person has read or deleted it already: nothing to push. */
  gone: number;
  /** JSON array of this person's fcm endpoints whose session is still valid. */
  endpoints: string;
  /** Comma-joined `pushed_at` of what was sent to this person in the last day and a half. */
  sentAt: string | null;
};

/** A message before its recipient's mark (`u`) is added. */
export type Message = Omit<PushMessage, "u">;

/**
 * Something to send now: a row's message (`rowId`), or a summary (`rowId` null), to these devices. A summary lists the
 * rows past the daily cap it stands for (`covers`): they are skipped only once it reached a device.
 */
export type Delivery = { rowId: string | null; userId: string; message: Message; endpoints: Endpoint[]; covers: string[] };

export type Plan = {
  deliveries: Delivery[];
  /** Rows to mark skipped: stale, read or deleted, switched off, or no device. Past-the-cap rows wait for their summary. */
  skip: string[];
  /** Why a skipped row was skipped, for the ones with a reason to show (`stale`, `no_device`); read, deleted and switched-off rows have none. */
  notes: Record<string, PushNote>;
  /** Rows held for later, with the time they may go (Unix ms) and why: `quiet_hours`, or `daily_cap` (a day with no summary to fold them into). */
  delay: { id: string; deliverAfter: number; note: PushNote }[];
};

/** Local date, minutes since local midnight and the Unix ms of local midnight (an hour out across a clock change; harmless). */
export function localDay(tz: string, now: number) {
  let clock: ReturnType<typeof localClock>;
  try {
    clock = localClock(tz, new Date(now));
  } catch {
    clock = localClock("UTC", new Date(now));
  }
  const minutes = clock.hour * 60 + clock.minute;
  return { date: clock.date, minutes, start: now - (now % MINUTE) - minutes * MINUTE };
}

/** Whether `minutes` falls in the quiet window [start, end), which may cross midnight. Equal start and end means no quiet hours. */
export function inQuietHours(minutes: number, start: number, end: number): boolean {
  if (start === end) return false;
  return start < end ? minutes >= start && minutes < end : minutes >= start || minutes < end;
}

function dueDate(data: string | null): string | null {
  try {
    const v = (JSON.parse(data ?? "null") as { dueDate?: unknown } | null)?.dueDate;
    return typeof v === "string" ? v : null;
  } catch {
    return null;
  }
}

const parseEndpoints = (json: string): Endpoint[] => {
  try {
    return (JSON.parse(json) as { id: string; token: string; summaryAt: number | null }[]).map((e) => ({ id: e.id, token: e.token, summaryAt: e.summaryAt }));
  } catch {
    return [];
  }
};

/**
 * Decides each row in order (oldest first). `fetchBudget` is how many sends (one per device) this run may make; a row
 * that does not fit stays pending for the next run. The summary ("N new in Trace") goes to a person's devices that
 * have not had one today, when rows went past the daily cap and the budget has room. Those rows are skipped only after
 * the summary reaches a device; with no summary (one already went today, no room) they are held to the person's next local day (`delay`).
 */
export function planPush(rows: readonly PendingRow[], now: number, fetchBudget: number): Plan {
  const plan: Plan = { deliveries: [], skip: [], notes: {}, delay: [] };
  let budget = fetchBudget;
  const people = new Map<string, { sent: number; over: string[]; endpoints: Endpoint[]; day: ReturnType<typeof localDay>; quiet: [number, number] }>();
  for (const row of rows) {
    const endpoints = parseEndpoints(row.endpoints);
    const day = localDay(row.tz, now);
    const person = people.get(row.userId) ?? {
      sent: (row.sentAt ?? "").split(",").filter((t) => t && Number(t) >= day.start).length,
      over: [],
      endpoints,
      day,
      quiet: [row.qs, row.qe],
    };
    people.set(row.userId, person);
    const due = row.kind === "bill_due" ? dueDate(row.data) : null;
    const stale = row.createdAt < now - STALE_MS || (!!due && due < day.date);
    if (row.gone || stale || !row.enabled[row.kind] || endpoints.length === 0) {
      plan.skip.push(row.id);
      if (!row.gone && stale) plan.notes[row.id] = "stale";
      else if (!row.gone && row.enabled[row.kind] && endpoints.length === 0) plan.notes[row.id] = "no_device";
    } else if (!row.urgent && inQuietHours(day.minutes, row.qs, row.qe)) {
      plan.delay.push({ id: row.id, deliverAfter: now - (now % MINUTE) + ((row.qe - day.minutes + 1440) % 1440) * MINUTE, note: "quiet_hours" });
    } else if (person.sent >= DAILY_CAP) {
      person.over.push(row.id);
    } else if (endpoints.length <= budget) {
      budget -= endpoints.length;
      person.sent++;
      plan.deliveries.push({ rowId: row.id, userId: row.userId, message: { id: row.id, kind: row.kind, title: row.title, body: row.body, link: row.link }, endpoints, covers: [] });
    }
  }
  for (const [userId, person] of people) {
    const targets = person.endpoints.filter((e) => (e.summaryAt ?? 0) < person.day.start);
    if (person.over.length === 0) continue;
    if (targets.length === 0 || targets.length > budget) {
      // No summary can go now: the rows past the cap wait for the person's next local day (after quiet hours that run
      // through midnight), so the next runs' 20-row read does not keep meeting them.
      const [qs, qe] = person.quiet;
      const next = person.day.start + 1440 * MINUTE + (inQuietHours(0, qs, qe) ? qe * MINUTE : 0);
      for (const id of person.over) plan.delay.push({ id, deliverAfter: next, note: "daily_cap" });
      continue;
    }
    budget -= targets.length;
    plan.deliveries.push({
      rowId: null,
      userId,
      message: { id: "summary", kind: "summary", title: `${person.over.length} new in Trace`, body: "Tap to see them.", link: "/notifications" },
      endpoints: targets,
      covers: person.over,
    });
  }
  return plan;
}
