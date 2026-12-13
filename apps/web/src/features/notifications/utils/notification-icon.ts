import { Bell, CalendarClock, ChartNoAxesColumn, CircleAlert, Gauge, ListChecks, type LucideIcon, Megaphone } from "lucide-react";

const ICONS: Record<string, LucideIcon> = {
  bill_due: CalendarClock,
  budget_near: Gauge,
  budget_over: CircleAlert,
  review_digest: ListChecks,
  weekly_recap: ChartNoAxesColumn,
  announcement: Megaphone,
};

/** The icon for a row's kind; a kind this build doesn't know (a newer server) gets the bell, never a crash. */
export function notificationIcon(kind: string): LucideIcon {
  return Object.hasOwn(ICONS, kind) ? (ICONS[kind] ?? Bell) : Bell;
}
