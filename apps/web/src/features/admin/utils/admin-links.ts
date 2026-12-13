/** Each admin tab and the permission it needs; a tab with none shows for every admin. */
export const ADMIN_LINKS = [
  { to: "/admin", label: "Overview", exact: true },
  { to: "/admin/controls", label: "App controls", exact: false },
  { to: "/admin/users", label: "Users", exact: false },
  { to: "/admin/activity", label: "Activity", exact: false },
  { to: "/admin/unmatched", label: "Unmatched messages", exact: false },
  { to: "/admin/messages", label: "Messages", exact: false, permission: "notifications.send" },
] as const;

export type AdminLink = (typeof ADMIN_LINKS)[number];

/** Whether the person may send messages to users (notifications.send). */
export function canSendMessages(permissions: readonly string[]): boolean {
  return permissions.includes("notifications.send");
}

/** The tabs this person may see. */
export function visibleAdminLinks(permissions: readonly string[]): AdminLink[] {
  return ADMIN_LINKS.filter((l) => !("permission" in l) || permissions.includes(l.permission));
}
