import type { Notification } from "@trace/shared/notifications";
import { notificationDetail } from "@trace/shared/notifications";
import { formatMoney } from "@trace/shared/money";
import { Trash2 } from "lucide-react";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";
import { ActionMenu } from "@/components/ui/action-menu";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { notificationIcon } from "../utils/notification-icon";
import { relativeTime } from "../utils/relative-time";

/**
 * One inbox row: a button (tap opens its screen and marks it read) beside a ••• menu with Delete. Unread rows are
 * set apart by a darker icon and a dot beside the time (and "unread" for a screen reader), not by colour alone. The amounts line is built here from the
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
    <li>
      <ListRow
        leading={<RowIcon icon={Icon} tone={unread ? "ink" : "neutral"} />}
        title={
          <>
            {item.title}
            {unread ? <span className="sr-only">, unread</span> : null}
          </>
        }
        meta={
          <span className="tabular flex items-center gap-2">
            {relativeTime(item.createdAt, now)}
            {unread ? <span className="size-2 rounded-full bg-hero" aria-hidden="true" /> : null}
          </span>
        }
        onClick={onOpen}
        trailing={<ActionMenu label={`More for ${item.title}`} items={[{ icon: Trash2, label: "Delete", destructive: true, onSelect: onDelete, disabled: !canWrite, reason }]} />}
      >
        <span className="block text-footnote text-ink2">{mask(item.body)}</span>
        {detail ? <span className="tabular block text-footnote text-ink">{detail}</span> : null}
      </ListRow>
    </li>
  );
}
