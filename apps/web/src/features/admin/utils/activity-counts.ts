import { AUDIT_ACTIONS } from "@trace/shared/admin";

/** How many of each kind of entry are in the window loaded, most first, with the log's own wording. */
export function countByAction(entries: readonly { action: string }[]): { action: string; label: string; count: number }[] {
  const counts = new Map<string, number>();
  for (const e of entries) counts.set(e.action, (counts.get(e.action) ?? 0) + 1);
  return [...counts]
    .map(([action, count]) => ({ action, label: AUDIT_ACTIONS[action as keyof typeof AUDIT_ACTIONS] ?? action, count }))
    .sort((a, b) => b.count - a.count || a.label.localeCompare(b.label));
}
