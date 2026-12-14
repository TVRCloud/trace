import { Link } from "@tanstack/react-router";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import type { QueueGroup } from "@trace/shared/admin-dashboard";
import { queueKindLabel, reasonLabel, timeText } from "../utils/delivery";
import { StatusPill } from "./status-pill";

/** Everything waiting, grouped: what it is, whether an admin sent it, why it waits, how many people, and when it goes out. */
export function QueueTable({ groups, now }: { groups: QueueGroup[]; now: number }) {
  return (
    <Table>
      <TableHeader>
        <TableRow className="hover:bg-transparent">
          <TableHead>What</TableHead>
          <TableHead className="hidden sm:table-cell">Kind</TableHead>
          <TableHead>Status</TableHead>
          <TableHead className="text-right">People</TableHead>
          <TableHead className="hidden md:table-cell">Goes out</TableHead>
        </TableRow>
      </TableHeader>
      <TableBody>
        {groups.map((g) => (
          <TableRow key={g.key}>
            <TableCell className="max-w-[min(22rem,40vw)]">
              {g.announcementId ? (
                <Link to="/admin/messages" search={{ id: g.announcementId }} className="block truncate rounded-sm text-subhead underline-offset-4 outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
                  {g.label}
                </Link>
              ) : (
                <span className="block truncate text-subhead">{g.label}</span>
              )}
            </TableCell>
            <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 sm:table-cell">{queueKindLabel(g.kind)}</TableCell>
            <TableCell>
              <StatusPill {...reasonLabel(g.reason)} />
            </TableCell>
            <TableCell className="tabular text-right text-subhead">{g.people.toLocaleString("en-IN")}</TableCell>
            <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 md:table-cell">{g.reason === "due" ? "On the next run" : timeText(g.deliverAt, now)}</TableCell>
          </TableRow>
        ))}
      </TableBody>
    </Table>
  );
}
