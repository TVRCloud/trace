import type { InfiniteData } from "@tanstack/react-query";
import type { NotificationPage } from "@trace/shared/notifications";

export type Inbox = InfiniteData<NotificationPage, string>;

const mapItems = (inbox: Inbox, change: (items: NotificationPage["items"]) => NotificationPage["items"]): Inbox => ({
  ...inbox,
  pages: inbox.pages.map((page) => ({ ...page, items: change(page.items) })),
});

/** The inbox with one row marked read (a row already read keeps its time). */
export const withRead = (inbox: Inbox, id: string, at: number): Inbox => mapItems(inbox, (items) => items.map((n) => (n.id === id && n.readAt === null ? { ...n, readAt: at } : n)));

/** The inbox with every loaded row marked read. */
export const withAllRead = (inbox: Inbox, at: number): Inbox => mapItems(inbox, (items) => items.map((n) => (n.readAt === null ? { ...n, readAt: at } : n)));

/** The inbox without one row. */
export const withoutRow = (inbox: Inbox, id: string): Inbox => mapItems(inbox, (items) => items.filter((n) => n.id !== id));

/** Whether any loaded row is unread. */
export const anyUnread = (inbox: Pick<Inbox, "pages">): boolean => inbox.pages.some((page) => page.items.some((n) => n.readAt === null));
