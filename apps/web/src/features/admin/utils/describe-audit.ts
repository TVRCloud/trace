import { AUDIT_ACTIONS } from "@trace/shared/admin";
import { APP_CONTROLS, isAppControlKey } from "@trace/shared/app-config";

/** A control value as people read it ("Blocked", "Dark premium"), falling back to the raw value. */
export function labelForValue(key: string | null, value: unknown): string {
  if (key && isAppControlKey(key)) {
    const option = (APP_CONTROLS[key].options as readonly { value: unknown; label: string }[]).find((o) => o.value === value);
    if (option) return option.label;
  }
  return value === null || value === undefined ? "—" : String(value);
}

/** One activity line: "Changed Mobile sign-in look: Dark premium → Light with sheet". */
export function describeAudit(entry: { action: string; target: string | null; before: unknown; after: unknown }): string {
  const what = AUDIT_ACTIONS[entry.action as keyof typeof AUDIT_ACTIONS] ?? entry.action;
  if (entry.action === "config.change" && entry.target) {
    const name = isAppControlKey(entry.target) ? APP_CONTROLS[entry.target].label : entry.target;
    return `Changed ${name}: ${labelForValue(entry.target, entry.before)} → ${labelForValue(entry.target, entry.after)}`;
  }
  return what;
}
