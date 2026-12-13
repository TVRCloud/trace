/** Each admin page: its menu label, page title, the one line that says what it is for, and the permission it needs (none: every admin). */
export const ADMIN_LINKS = [
  { to: "/admin", label: "Overview", title: "Overview", description: "How the app is doing and what changed lately.", exact: true },
  { to: "/admin/users", label: "Users", title: "Users", description: "Everyone with an account: role, when they joined and when they were last here.", exact: false },
  { to: "/admin/messages", label: "Messages", title: "Messages", description: "Write to everyone or to chosen people, and see how many read it.", exact: false, permission: "notifications.send" },
  { to: "/admin/activity", label: "Activity", title: "Activity", description: "The permanent record of what admins changed and viewed.", exact: false },
  { to: "/admin/controls", label: "App controls", title: "App controls", description: "Settings every Trace app picks up within a minute.", exact: false },
  { to: "/admin/unmatched", label: "Unmatched", title: "Unmatched messages", description: "Bank message shapes the parsers couldn't read, most seen first.", exact: false },
] as const;

export type AdminLink = (typeof ADMIN_LINKS)[number];

/** Whether the person may send messages to users (notifications.send). */
export function canSendMessages(permissions: readonly string[]): boolean {
  return permissions.includes("notifications.send");
}

/** The pages this person may see. */
export function visibleAdminLinks(permissions: readonly string[]): AdminLink[] {
  return ADMIN_LINKS.filter((l) => !("permission" in l) || permissions.includes(l.permission));
}

/** The admin page a path belongs to (the longest match, so /admin/users/x is Users); Overview for anything else. */
export function adminLinkFor(pathname: string): AdminLink {
  const path = pathname.replace(/\/+$/, "") || "/";
  const match = ADMIN_LINKS.filter((l) => l.to !== "/admin" && (path === l.to || path.startsWith(`${l.to}/`)));
  return match[0] ?? ADMIN_LINKS[0];
}
