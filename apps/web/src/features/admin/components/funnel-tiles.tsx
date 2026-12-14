import { CheckCheck, Clock, Inbox, Smartphone } from "lucide-react";
import { type Funnel, readText } from "../utils/delivery";
import { AdminStatTile } from "./admin-stat-tile";
import { StatStrip } from "./stat-strip";

const n = (v: number) => v.toLocaleString("en-IN");

/** The four numbers of a sent message: in the inbox, sent to a phone, waiting, read. */
export function FunnelTiles({ funnel }: { funnel: Funnel }) {
  const none = { loading: false, failed: false, onRetry: () => {} };
  return (
    <StatStrip>
      <AdminStatTile icon={Inbox} label="In their inbox" value={n(funnel.recipients)} note="Everyone who got it" {...none} />
      <AdminStatTile icon={Smartphone} label="Sent to a phone" value={n(funnel.sentToPhone)} note="Push delivered to the phone" {...none} />
      <AdminStatTile icon={Clock} label="Waiting" value={n(funnel.waiting)} note="Quiet hours, daily limit or retrying" {...none} />
      <AdminStatTile icon={CheckCheck} label="Read" value={n(funnel.read)} note={`${readText(funnel)} of the people who got it`} {...none} />
    </StatStrip>
  );
}
