import type { AdminMe } from "../api/admin-api";

const PERMISSION_LABELS: Record<string, string> = {
  "config.read": "see app controls",
  "config.write": "change app controls",
  "audit.read": "see admin activity",
  "users.read": "see the user list",
  "notifications.send": "send messages",
};

/** What this admin may do, as one quiet line (the server checks it again on every call). */
export function YourAccess({ me }: { me: AdminMe }) {
  return (
    <p className="text-footnote text-ink2">
      Your access: {me.role}. You can {me.permissions.map((p) => PERMISSION_LABELS[p] ?? p).join(", ")}.
    </p>
  );
}
