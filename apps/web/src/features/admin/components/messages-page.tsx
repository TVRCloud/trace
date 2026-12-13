import { useQuery } from "@tanstack/react-query";
import { adminMeQuery } from "../api/admin-api";
import { canSendMessages } from "../utils/admin-links";
import { AdminForbidden } from "./admin-forbidden";
import { AnnouncementHistory } from "./announcement-history";
import { ComposePanel } from "./compose-panel";

/**
 * Messages (ADR 0038): write a message to everyone or chosen people, then see what was sent. Needs
 * notifications.send; the server checks it again on every call. `preselect` is the email from Users > Send message.
 */
export function MessagesPage({ preselect }: { preselect?: string }) {
  const { data: me } = useQuery(adminMeQuery);
  if (!me) return null;
  if (!canSendMessages(me.permissions)) return <AdminForbidden />;
  return (
    <div className="grid gap-8">
      <ComposePanel preselect={preselect} />
      <AnnouncementHistory />
    </div>
  );
}
