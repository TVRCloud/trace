import { ANNOUNCEMENT_LINKS } from "@trace/shared/notifications";
import { ANNOUNCEMENT_BODY_MAX, ANNOUNCEMENT_TITLE_MAX, ANNOUNCEMENT_USERS_MAX } from "@trace/shared/notifications-schemas";

// Pure rules for the Messages page (compose, preview, confirm, history). The limits match the server's
// createAnnouncementSchema, so a form that passes here passes there.

export const TITLE_MAX = ANNOUNCEMENT_TITLE_MAX;
export const BODY_MAX = ANNOUNCEMENT_BODY_MAX;
export const MAX_PEOPLE = ANNOUNCEMENT_USERS_MAX;

// Plain text only, as the server requires: no control characters, so no line breaks or tabs.
const PLAIN_TEXT = "Use plain text, without line breaks.";
const hasControls = (text: string) => [...text].some((c) => c.charCodeAt(0) <= 0x1f || (c.charCodeAt(0) >= 0x7f && c.charCodeAt(0) <= 0x9f));

export { ANNOUNCEMENT_LINKS };

export type Audience = "all" | "users";
export type Person = { id: string; name: string; email: string };
export type ComposeValues = { title: string; body: string; audience: Audience; people: Person[] };
export type ComposeErrors = { title?: string; body?: string; people?: string };

/** "12 / 80", the live counter under a field. */
export function countText(text: string, max: number): string {
  return `${text.length} / ${max}`;
}

/** "1 person" / "12 people". */
export function peopleText(count: number): string {
  return `${count.toLocaleString("en-IN")} ${count === 1 ? "person" : "people"}`;
}

/** What is wrong with the form, in words that say how to fix it. `everyone` is the loaded audience size (null while unknown). */
export function validateCompose(values: ComposeValues, everyone: number | null): ComposeErrors {
  const errors: ComposeErrors = {};
  const title = values.title.trim();
  const body = values.body.trim();
  if (!title) errors.title = "Add a title.";
  else if (title.length > TITLE_MAX) errors.title = `Use at most ${TITLE_MAX} characters.`;
  else if (hasControls(title)) errors.title = PLAIN_TEXT;
  if (!body) errors.body = "Write a message.";
  else if (body.length > BODY_MAX) errors.body = `Use at most ${BODY_MAX} characters.`;
  else if (hasControls(body)) errors.body = PLAIN_TEXT;
  if (values.audience === "users") {
    if (values.people.length === 0) errors.people = "Choose at least one person.";
    else if (values.people.length > MAX_PEOPLE) errors.people = `Choose at most ${MAX_PEOPLE} people.`;
  } else if (everyone === null) errors.people = "Couldn't load how many people this reaches. Try again.";
  else if (everyone === 0) errors.people = "Nobody to send to yet.";
  return errors;
}

/** The confirm dialog's words: always names how many people get it. */
export function confirmCopy(audience: Audience, count: number, urgent = false): { title: string; message: string; action: string } {
  const title = audience === "all" ? `Send to everyone (${peopleText(count)})?` : `Send to ${peopleText(count)}?`;
  const push = urgent
    ? "It's urgent: the push notification goes out even during quiet hours."
    : "They get it in their inbox and as a push notification, held until quiet hours end.";
  return { title, message: `${push} You can't take it back.`, action: urgent ? "Send as urgent" : "Send" };
}

/** The toast after a send. */
export function sentText(recipients: number): string {
  return `Sent to ${peopleText(recipients)}`;
}

/** The preview's words, with placeholders until something is typed. */
export function previewText(title: string, body: string): { title: string; body: string } {
  return { title: title.trim() || "Your title", body: body.trim() || "Your message appears here." };
}

/** The first non-empty line of a message, for a history row. */
export function firstLine(body: string): string {
  return body.split(/\r?\n/).find((l) => l.trim())?.trim() ?? "";
}

/** "Everyone" or "Chosen people" for a history row. */
export function audienceLabel(audience: string): string {
  return audience === "all" ? "Everyone" : "Chosen people";
}

/** Adds a person once, up to MAX_PEOPLE; returns the same list when it can't. */
export function addPerson(people: readonly Person[], person: Person): readonly Person[] {
  if (people.length >= MAX_PEOPLE || people.some((p) => p.id === person.id)) return people;
  return [...people, person];
}

export function removePerson(people: readonly Person[], id: string): readonly Person[] {
  return people.filter((p) => p.id !== id);
}

/** The label for a link route (none opens the inbox); the route itself when it isn't listed. */
export function linkLabel(route: string | null): string {
  if (route === null) return "Inbox";
  return ANNOUNCEMENT_LINKS.find((l) => l.route === route)?.label ?? route;
}

/** How much of an announcement was read, 0 to 1 (0 when it had no recipients), for the bar in the history. */
export function readShare(readCount: number, recipients: number): number {
  if (recipients <= 0) return 0;
  return Math.min(1, Math.max(0, readCount / recipients));
}

/** "37%" for the same share, whole numbers. */
export function readPercent(readCount: number, recipients: number): string {
  return `${Math.round(readShare(readCount, recipients) * 100)}%`;
}

/** The lock-screen line Android shows when the content is hidden. */
export const LOCK_SCREEN_LINE = "Trace: New alert";
