import { type CaptureReason, REASON_TEXT } from "@trace/shared/captures";
import { Badge } from "@/components/ui/badge";
import { TableCell, TableRow } from "@/components/ui/table";
import type { CaptureFormat } from "../api/admin-api";
import { outlineParts } from "../utils/outline-parts";

const day = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium" });

/** One message shape: why it failed, its masked outline (digits and amounts as placeholders), who sent it and how often it came. */
export function UnmatchedRow({ item }: { item: CaptureFormat }) {
  return (
    <TableRow>
      <TableCell className="sm:min-w-64">
        <Badge variant="outline" className="mb-1.5">
          {REASON_TEXT[item.reason as CaptureReason] ?? item.reason}
        </Badge>
        <p className="break-words text-body-sm">
          {outlineParts(item.format).map((part, i) =>
            part.token ? (
              <span key={i} className="text-ink3">
                {part.text}
              </span>
            ) : (
              <span key={i}>{part.text}</span>
            ),
          )}
        </p>
      </TableCell>
      <TableCell className="hidden whitespace-nowrap text-footnote md:table-cell">
        <p>{item.sender}</p>
        <p className="text-ink2">Parser v{item.parserVersion}</p>
      </TableCell>
      <TableCell className="tabular text-right text-subhead">
        <span aria-label={`Seen ${item.count} times`}>{item.count.toLocaleString("en-IN")}</span>
      </TableCell>
      <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 lg:table-cell">
        <p>Last {day.format(item.lastSeenAt)}</p>
        <p>First {day.format(item.firstSeenAt)}</p>
      </TableCell>
    </TableRow>
  );
}
