import { AUDIT_ACTIONS } from "@trace/shared/admin";
import { APP_CONTROLS, isAppControlKey } from "@trace/shared/app-config";
import { labelForValue } from "./describe-audit";
import { peopleText } from "./announcement";

type Entry = { action: string; target: string | null; before: unknown; after: unknown; actor: { id: string; name: string } | null };

/** Keys that could hold a secret are never shown, whatever the entry says. */
const SECRET_KEY = /pass(word|code)?|token|secret|cookie|authorization|api[-_ ]?key|credential|session/i;

/** The sentence for an entry: "Changed Mobile sign-in look" and the like, without the values (they have their own columns). */
export function auditTitle(entry: Entry): string {
  if (entry.action === "config.change" && entry.target) return `Changed ${isAppControlKey(entry.target) ? APP_CONTROLS[entry.target].label : entry.target}`;
  if (entry.action === "announcement.send") {
    const after = asRecord(entry.after);
    const title = typeof after?.title === "string" ? after.title : null;
    return title ? `Sent “${title}”` : "Sent an announcement";
  }
  return AUDIT_ACTIONS[entry.action as keyof typeof AUDIT_ACTIONS] ?? entry.action;
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === "object" && !Array.isArray(value) ? (value as Record<string, unknown>) : null;
}

/** A short summary for the row: the change as "Allowed to Blocked", or who got a message. */
export function auditSummary(entry: Entry): string {
  if (entry.action === "config.change") return `${labelForValue(entry.target, entry.before)} to ${labelForValue(entry.target, entry.after)}`;
  if (entry.action === "announcement.send") {
    const after = asRecord(entry.after);
    const count = typeof after?.recipients === "number" ? peopleText(after.recipients) : "people";
    const who = after?.audience === "all" ? "Everyone" : "Chosen people";
    return `${who}, ${count}${after?.urgent === true ? ", urgent" : ""}`;
  }
  if (entry.action === "users.view") {
    const after = asRecord(entry.after);
    return after?.searched === true ? "Searched the list" : after?.page === "more" ? "Opened a later page" : "Opened the list";
  }
  return "";
}

export type DetailRow = { label: string; value: string };

const LABELS: Record<string, string> = { title: "Title", audience: "Audience", recipients: "Recipients", urgent: "Urgent", searched: "Searched", page: "Page" };

function show(value: unknown): string {
  if (value === null || value === undefined) return "None";
  if (typeof value === "boolean") return value ? "Yes" : "No";
  if (typeof value === "object") return "Not shown";
  return String(value);
}

/** The before and after of an entry as plain rows, with anything secret-looking left out. */
export function auditDetails(entry: Entry): { before: DetailRow[]; after: DetailRow[] } {
  const rows = (value: unknown): DetailRow[] => {
    const record = asRecord(value);
    if (record) {
      return Object.entries(record)
        .filter(([key]) => !SECRET_KEY.test(key))
        .map(([key, v]) => ({ label: LABELS[key] ?? key, value: show(v) }));
    }
    if (value === null || value === undefined) return [];
    return [{ label: "Value", value: entry.action === "config.change" ? labelForValue(entry.target, value) : show(value) }];
  };
  return { before: rows(entry.before), after: rows(entry.after) };
}

/** The people who appear in the loaded entries, once each, by name. */
export function auditActors(entries: readonly Entry[]): { id: string; name: string }[] {
  const seen = new Map<string, string>();
  for (const e of entries) if (e.actor) seen.set(e.actor.id, e.actor.name);
  return [...seen].map(([id, name]) => ({ id, name })).sort((a, b) => a.name.localeCompare(b.name, "en", { sensitivity: "base" }));
}

/** Who last changed this control, from the loaded entries (newest first), or null when none is loaded. */
export function lastChanger(entries: readonly (Entry & { createdAt: number })[], key: string): { name: string; at: number } | null {
  const hit = entries.find((e) => e.action === "config.change" && e.target === key && e.actor);
  return hit?.actor ? { name: hit.actor.name, at: hit.createdAt } : null;
}
