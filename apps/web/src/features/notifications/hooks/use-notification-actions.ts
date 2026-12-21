import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { useOnline } from "@/hooks/use-online";
import type { Notification } from "@trace/shared/notifications";
import { markAllNotificationsRead, markNotificationRead, notificationsQuery, removeNotification, unreadQuery } from "../api/notifications-api";
import { type Inbox, anyUnread, withAllRead, withRead, withoutRow } from "../utils/inbox-cache";
import { notificationDestination } from "../utils/notification-target";

/**
 * What a person does with the inbox: open a row (marks it read, then goes to its screen), mark everything read, delete
 * one. Each patches the loaded pages at once and the bell's flag (also in Home's overview, which carries it too), so
 * nothing refetches the whole inbox. Deletes and "Mark all as read" are never queued (states.md section 4): the page
 * disables them offline.
 */
export function useNotificationActions() {
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const online = useOnline();
  const key = notificationsQuery.queryKey;

  const setFlag = (hasUnread: boolean) => {
    queryClient.setQueryData(unreadQuery.queryKey, { hasUnread });
    // Home's overview holds the same flag; keep it from putting the dot back.
    queryClient.setQueryData<{ hasUnread?: boolean }>(["overview"], (o) => (o ? { ...o, hasUnread } : o));
  };
  // After a change, the loaded pages know the flag unless unread rows may sit on pages not loaded yet.
  const refreshFlag = () => {
    const inbox = queryClient.getQueryData<Inbox>(key);
    if (inbox && anyUnread(inbox)) return setFlag(true);
    if (inbox && inbox.pages.at(-1)?.nextCursor === null) return setFlag(false);
    return queryClient.invalidateQueries({ queryKey: unreadQuery.queryKey });
  };

  const read = useMutation({
    mutationFn: markNotificationRead,
    meta: { action: "mark it as read" },
    onSuccess: (row) => {
      queryClient.setQueryData<Inbox>(key, (i) => (i ? withRead(i, row.id, row.readAt ?? Date.now()) : i));
      return refreshFlag();
    },
  });

  const readAll = useMutation({
    mutationFn: markAllNotificationsRead,
    meta: { action: "mark everything as read" },
    onSuccess: () => {
      queryClient.setQueryData<Inbox>(key, (i) => (i ? withAllRead(i, Date.now()) : i));
      setFlag(false);
    },
  });

  const remove = useMutation({
    mutationFn: removeNotification,
    meta: { action: "delete it" },
    onSuccess: (_none, id) => {
      queryClient.setQueryData<Inbox>(key, (i) => (i ? withoutRow(i, id) : i));
      return refreshFlag();
    },
  });

  /** Opens the row's screen at once; marking it read goes on in the background (skipped offline: it just opens). */
  function open(n: Notification) {
    if (n.readAt === null && online) read.mutate(n.id);
    const { to, week } = notificationDestination(n);
    void navigate(to === "/weekly-review" ? { to, search: { week } } : { to });
  }

  return { open, readAll, remove };
}
