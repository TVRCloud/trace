import type { Notification } from "@trace/shared/notifications";
import { notificationDetail } from "@trace/shared/notifications";
import { formatMoney } from "@trace/shared/money";
import { CalendarClock, ChartNoAxesColumn, CircleAlert, Gauge, ListChecks, type LucideIcon, Trash2 } from "lucide-react";
import { ActionMenu } from "@/components/ui/action-menu";
import { cn } from "@/lib/utils";
import { relativeTime } from "../utils/relative-time";

const ICONS: Record<Notification["kind"], LucideIcon> = {
  bill_due: CalendarClock,
  budget_near: Gauge,
  budget_over: CircleAlert,
  review_digest: ListChecks,
  weekly_recap: ChartNoAxesColumn,
};

/**
 * One inbox row: a button (tap opens its screen and marks it read) beside a ••• menu with Delete. Unread rows are
 * set apart by a heavier title and an ember dot, not by colour alone. The amounts line is built here from the
 * row's data, in the base currency.
 */
export function NotificationRow({
  item,
  now,
  onOpen,
  onDelete,
  canWrite,
  reason,
}: {
  item: Notification;
  now: number;
  onOpen: () => void;
  onDelete: () => void;
  canWrite: boolean;
  reason?: string;
}) {
  const Icon = ICONS[item.kind];
  const unread = item.readAt === null;
  const detail = notificationDetail(item.kind, item.data, (paise) => formatMoney(paise));
  return (
    <li className="flex items-center gap-1 rounded-xl bg-card pr-1 ring-1 ring-line2">
      <button
        type="button"
        onClick={onOpen}
        className="flex min-h-16 min-w-0 flex-1 items-center gap-3 rounded-xl p-3 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
          <Icon className="size-5" />
        </span>
        <span className="min-w-0 flex-1">
          <span className={cn("block text-body-sm", unread ? "font-semibold text-ink" : "text-ink")}>
            {item.title}
            {unread ? <span className="sr-only">, unread</span> : null}
          </span>
          <span className="block text-footnote text-ink2">{item.body}</span>
          {detail ? <span className="block text-footnote text-ink">{detail}</span> : null}
          <span className="block text-caption text-ink2">{relativeTime(item.createdAt, now)}</span>
        </span>
        {unread ? <span className="size-2.5 shrink-0 rounded-full bg-hero" aria-hidden="true" /> : null}
      </button>
      <ActionMenu
        label={`More for ${item.title}`}
        items={[{ icon: Trash2, label: "Delete", destructive: true, onSelect: onDelete, disabled: !canWrite, reason }]}
      />
    </li>
  );
}
