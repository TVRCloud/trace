import type { Notification } from "@trace/shared/notifications";
import { notificationDetail } from "@trace/shared/notifications";
import { formatMoney } from "@trace/shared/money";
import { Trash2 } from "lucide-react";
import { ActionMenu } from "@/components/ui/action-menu";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { notificationIcon } from "../utils/notification-icon";
import { relativeTime } from "../utils/relative-time";

/**
 * One inbox row: a button (tap opens its screen and marks it read) beside a ••• menu with Delete. Unread rows are
 * set apart by a heavier title and a dot beside the time, not by colour alone. The amounts line is built here from the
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
  const { mask } = useHideBalance();
  const Icon = notificationIcon(item.kind);
  const unread = item.readAt === null;
  const detail = notificationDetail(item.kind, item.data, (paise) => mask(formatMoney(paise)));
  return (
    <li className="flex items-center gap-1 pr-1">
      <button
        type="button"
        onClick={onOpen}
        className="flex min-h-16 min-w-0 flex-1 items-start gap-3 rounded-md px-3 py-3 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span className={cn("grid size-10 shrink-0 place-items-center rounded-full bg-card2", unread ? "text-ink" : "text-ink2")} aria-hidden="true">
          <Icon className="size-5" />
        </span>
        <span className="min-w-0 flex-1">
          <span className="flex items-baseline justify-between gap-3">
            <span className={cn("min-w-0 text-body-sm", unread ? "font-semibold text-ink" : "text-ink")}>
              {item.title}
              {unread ? <span className="sr-only">, unread</span> : null}
            </span>
            <span className="tabular flex shrink-0 items-center gap-2 text-caption text-ink2">
              {relativeTime(item.createdAt, now)}
              {unread ? <span className="size-2 rounded-full bg-hero" aria-hidden="true" /> : null}
            </span>
          </span>
          <span className="block text-footnote text-ink2">{mask(item.body)}</span>
          {detail ? <span className="tabular block text-footnote text-ink">{detail}</span> : null}
        </span>
      </button>
      <ActionMenu
        label={`More for ${item.title}`}
        items={[{ icon: Trash2, label: "Delete", destructive: true, onSelect: onDelete, disabled: !canWrite, reason }]}
      />
    </li>
  );
}
