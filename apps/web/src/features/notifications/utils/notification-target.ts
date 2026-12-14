import { type Notification, parseAppLink } from "@trace/shared/notifications";

/** The web routes an inbox row can open. The server sends `link` as an app route (NOTIFICATION_LINKS in packages/shared). */
const TARGETS = ["/recurring", "/plan", "/review", "/weekly-review", "/transactions", "/accounts", "/settings", "/notifications"] as const;
export type NotificationTarget = (typeof TARGETS)[number] | "/overview";

/** Where a tap on a row goes: the link's path when this app has that screen, otherwise Home. */
export function notificationTarget(link: string): NotificationTarget {
  const { path } = parseAppLink(link);
  return (TARGETS as readonly string[]).includes(path) ? (path as NotificationTarget) : "/overview";
}

/**
 * Where a tap on a row goes, with the week a recap is about. The link carries `?week=` (new rows); an older recap row
 * has the plain link, so its `data.from` (the week's first day) stands in. Anything that is not a real date is dropped.
 */
export function notificationDestination(n: Pick<Notification, "link" | "kind" | "data">): { to: NotificationTarget; week?: string } {
  const to = notificationTarget(n.link);
  if (to !== "/weekly-review") return { to };
  const fromData = n.kind === "weekly_recap" && typeof n.data?.from === "string" ? parseAppLink(`/weekly-review?week=${n.data.from}`).week : undefined;
  const week = parseAppLink(n.link).week ?? fromData;
  return week ? { to, week } : { to };
}
