import { useQuery } from "@tanstack/react-query";
import { adminMeQuery } from "../api/admin-api";
import { canSendMessages } from "../utils/admin-links";
import { AdminForbidden } from "./admin-forbidden";
import { MessageComposer } from "./message-composer";

/**
 * Messages (ADR 0038): write a message to everyone or chosen people, see it as they will, then see what was sent. Needs
 * notifications.send; the server checks it again on every call. `preselect` is the email from Users > Send message.
 */
export function MessagesPage({ preselect }: { preselect?: string | undefined }) {
  const { data: me } = useQuery(adminMeQuery);
  if (!me) return null;
  if (!canSendMessages(me.permissions)) return <AdminForbidden />;
  return <MessageComposer preselect={preselect} />;
}
