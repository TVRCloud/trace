/** The web routes an inbox row can open. The server sends `link` as an app route (NOTIFICATION_LINKS in packages/shared). */
const TARGETS = ["/recurring", "/plan", "/review", "/weekly-review", "/transactions", "/accounts", "/settings", "/notifications"] as const;
export type NotificationTarget = (typeof TARGETS)[number] | "/overview";

/** Where a tap on a row goes: the link when this app has that screen, otherwise Home. */
export function notificationTarget(link: string): NotificationTarget {
  return (TARGETS as readonly string[]).includes(link) ? (link as NotificationTarget) : "/overview";
}
