import { useQuery } from "@tanstack/react-query";
import { adminMeQuery } from "../api/admin-api";
import { canSendMessages } from "../utils/admin-links";
import type { MessagesSearch } from "../utils/messages-search";
import { AdminForbidden } from "./admin-forbidden";
import { MessagesConsole } from "./messages-console";

/**
 * Messages (ADR 0038): what was sent and how it landed, what is waiting to go out, and a panel to write a new one. Needs
 * notifications.send; the server checks it again on every call. `to` is the email from Users > Send message.
 */
export function MessagesPage({ to, tab, id }: MessagesSearch) {
  const { data: me } = useQuery(adminMeQuery);
  if (!me) return null;
  if (!canSendMessages(me.permissions)) return <AdminForbidden />;
  return <MessagesConsole preselect={to} tab={tab ?? "sent"} id={id} />;
}
