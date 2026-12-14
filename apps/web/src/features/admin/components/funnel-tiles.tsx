import { CheckCheck, Clock, Inbox, Smartphone } from "lucide-react";
import { type Funnel, readText } from "../utils/delivery";
import { StatTile } from "@/components/layout/stat-tile";
import { StatStrip } from "@/components/layout/stat-strip";

const n = (v: number) => v.toLocaleString("en-IN");

/** The four numbers of a sent message: in the inbox, sent to a phone, waiting, read. */
export function FunnelTiles({ funnel }: { funnel: Funnel }) {
  return (
    <StatStrip>
      <StatTile icon={Inbox} label="In their inbox" value={n(funnel.recipients)} note="Everyone who got it" />
      <StatTile icon={Smartphone} label="Sent to a phone" value={n(funnel.sentToPhone)} note="Push delivered to the phone" />
      <StatTile icon={Clock} label="Waiting" value={n(funnel.waiting)} note="Quiet hours, daily limit or retrying" />
      <StatTile icon={CheckCheck} label="Read" value={n(funnel.read)} note={`${readText(funnel)} of the people who got it`} />
    </StatStrip>
  );
}
