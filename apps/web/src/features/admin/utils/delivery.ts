// Plain-language rules for the Messages page: statuses, what happens on send, and the delivery queue's wording.

import type { AnnouncementPerson, AnnouncementPhone, AnnouncementPreview, AnnouncementStatus, QueueReason } from "@trace/shared/admin-dashboard";
import { DAILY_CAP, type PushNote } from "@trace/shared/notifications";

export type { AnnouncementStatus, AnnouncementPhone as PhoneState, QueueReason };
export type Tone = "ok" | "wait" | "quiet";

const clock = new Intl.DateTimeFormat("en-IN", { hour: "2-digit", minute: "2-digit", hour12: false });
const dayTime = new Intl.DateTimeFormat("en-IN", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit", hour12: false });

const dayKey = (at: number) => {
  const d = new Date(at);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
};

/** "08:00" today, "yesterday, 08:00" or "tomorrow, 08:00" a day either side, "15 Dec, 08:00" otherwise. */
export function timeText(at: number, now = Date.now()): string {
  const days = Math.round((dayKey(at) - dayKey(now)) / 86_400_000);
  if (days === 0) return clock.format(at);
  if (days === -1) return `yesterday, ${clock.format(at)}`;
  if (days === 1) return `tomorrow, ${clock.format(at)}`;
  return dayTime.format(at);
}

/** The pill for a sent message in the list. Words always; the tone only picks the look. */
export function statusLabel(status: AnnouncementStatus): { label: string; tone: Tone } {
  switch (status) {
    case "delivered":
      return { label: "Delivered", tone: "ok" };
    case "waiting":
      return { label: "Waiting", tone: "wait" };
    case "partly":
      return { label: "Partly delivered", tone: "wait" };
    case "inbox_only":
      return { label: "Inbox only", tone: "quiet" };
  }
}

const NOTE_TEXT: Record<PushNote, string> = {
  quiet_hours: "quiet hours",
  daily_cap: "daily limit",
  retry: "retrying",
  no_device: "no phone set up",
  stale: "too old to send",
  summarised: "got a summary push",
};

/** The reason a push is held, or was left to the inbox, in plain words. */
export function noteText(note: PushNote | null): string | null {
  return note ? NOTE_TEXT[note] : null;
}

/** One person's phone status: "Sent 09:14", "Waiting: quiet hours until 08:00", "Inbox only: no phone set up". */
export function phoneStatus(person: Pick<AnnouncementPerson, "phone" | "note" | "pushedAt" | "deliverAt">, now = Date.now()): { label: string; tone: Tone } {
  const note = noteText(person.note);
  // A message over the daily limit folds into one summary push: that is a delivery, whatever the phone state says.
  if (person.note === "summarised") return { label: "Got a summary push", tone: "ok" };
  switch (person.phone) {
    case "sent":
      return { label: person.pushedAt ? `Sent ${timeText(person.pushedAt, now)}` : "Sent to phone", tone: "ok" };
    case "waiting": {
      // The server sets `deliverAt` only for a future quiet-hours or daily-limit hold; otherwise it is on its way.
      const until = person.deliverAt ? ` until ${timeText(person.deliverAt, now)}` : "";
      const why = note ? `: ${note}` : person.deliverAt ? "" : ": going out now";
      return { label: `Waiting${why}${until}`, tone: "wait" };
    }
    case "inbox_only":
      return { label: note ? `Inbox only: ${note}` : "Inbox only", tone: "quiet" };
  }
}

export type Funnel = { recipients: number; sentToPhone: number; waiting: number; inboxOnly: number; read: number };
export type FunnelSegment = { key: "sentToPhone" | "waiting" | "inboxOnly"; label: string; count: number; share: number };

/** The stacked bar's parts, in order; the shares add up to 1 (or all 0 with no recipients). */
export function funnelSegments(funnel: Funnel): FunnelSegment[] {
  const parts: [FunnelSegment["key"], string, number][] = [
    ["sentToPhone", "Sent to a phone", funnel.sentToPhone],
    ["waiting", "Waiting", funnel.waiting],
    ["inboxOnly", "Inbox only", funnel.inboxOnly],
  ];
  return parts.map(([key, label, count]) => ({ key, label, count, share: funnel.recipients > 0 ? count / funnel.recipients : 0 }));
}

/** "37%" of recipients who read it. */
export function readText(funnel: Funnel): string {
  return funnel.recipients > 0 ? `${Math.round((funnel.read / funnel.recipients) * 100)}%` : "0%";
}

export type SendPreview = AnnouncementPreview;

const people = (n: number) => `${n.toLocaleString("en-IN")} ${n === 1 ? "person" : "people"}`;

/**
 * What will happen when this is sent, as short plain sentences (the right-hand summary). Quiet hours end at a different
 * time for each person, so no clock time is named. `instant` is the people who get the push now (the server leaves out
 * quiet hours, unless urgent, and the daily limit); a big batch takes the sender a few minutes.
 */
export function previewSentences(preview: SendPreview, urgent: boolean): string[] {
  const out: string[] = [];
  if (preview.recipients === 0) return ["No one will get this: nobody chosen has messages turned on."];
  out.push(`${people(preview.recipients)} get it in their inbox now.`);
  if (preview.instant > 0) out.push(`${people(preview.instant)} get it on their phone within ${preview.instant > 20 ? "a few minutes" : "a minute"}.`);
  const quiet = urgent ? 0 : preview.inQuietHours;
  if (quiet > 0) out.push(`${people(quiet)} ${quiet === 1 ? "is" : "are"} in quiet hours and ${quiet === 1 ? "gets" : "get"} it when their quiet hours end.`);
  if (preview.summaryOnly > 0) out.push(`${people(preview.summaryOnly)} already had ${DAILY_CAP} today: they get one summary push now.`);
  const later = Math.max(0, preview.overCap - preview.summaryOnly);
  if (later > 0) out.push(`${people(later)} already had ${DAILY_CAP} today: they get it tomorrow.`);
  if (preview.inboxOnly > 0) out.push(`${people(preview.inboxOnly)} ${preview.inboxOnly === 1 ? "has" : "have"} no phone set up, so only ${preview.inboxOnly === 1 ? "sees" : "see"} it in the inbox.`);
  return out;
}

/** The queue's reason as a pill. */
export function reasonLabel(reason: QueueReason): { label: string; tone: Tone } {
  switch (reason) {
    case "quiet_hours":
      return { label: "Quiet hours", tone: "quiet" };
    case "daily_cap":
      return { label: "Over today's limit", tone: "wait" };
    case "retry":
      return { label: "Retrying", tone: "wait" };
    case "due":
      return { label: "Due now", tone: "ok" };
  }
}

/** Admin messages say what they are; everything else is automatic (bill reminders, weekly recap and the like). */
export function queueKindLabel(kind: string): string {
  return kind === "announcement" ? "Admin message" : "Automatic";
}

/** "just now", "3 min ago", or "No push sent yet". */
export function lastPushText(lastPushAt: number | null, now: number): string {
  if (lastPushAt === null) return "No push sent yet";
  const min = Math.floor(Math.max(0, now - lastPushAt) / 60_000);
  if (min < 1) return "Last push sent just now";
  if (min < 60) return `Last push sent ${min} min ago`;
  const hours = Math.floor(min / 60);
  return hours < 24 ? `Last push sent ${hours} h ago` : `Last push sent ${Math.floor(hours / 24)} days ago`;
}
