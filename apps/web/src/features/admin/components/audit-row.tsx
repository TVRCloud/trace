import { ChevronRight, CircleAlert, Megaphone, ShieldCheck, SlidersHorizontal, Users } from "lucide-react";
import { useId, useState } from "react";
import { TableCell, TableRow } from "@/components/ui/table";
import { cn } from "@/lib/utils";
import type { AuditEntry } from "../api/admin-api";
import { auditSummary, auditTitle } from "../utils/audit-entries";
import { relativeTime } from "../utils/relative-time";
import { AuditDetails } from "./audit-details";

const exact = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

const ICONS: Record<string, typeof SlidersHorizontal> = {
  "config.change": SlidersHorizontal,
  "step_up.success": ShieldCheck,
  "step_up.failure": CircleAlert,
  "users.view": Users,
  "announcement.send": Megaphone,
};

/** One log entry; the arrow opens its before and after underneath. */
export function AuditRow({ entry, now }: { entry: AuditEntry; now: number }) {
  const [open, setOpen] = useState(false);
  const detailsId = useId();
  const Icon = ICONS[entry.action] ?? SlidersHorizontal;
  const summary = auditSummary(entry);
  return (
    <>
      <TableRow data-state={open ? "open" : undefined} className={cn(open && "border-b-0")}>
        <TableCell className="w-px pr-0 pl-2">
          <button
            type="button"
            aria-expanded={open}
            aria-controls={detailsId}
            aria-label={`${open ? "Hide" : "Show"} details: ${auditTitle(entry)}`}
            onClick={() => setOpen((v) => !v)}
            className="grid size-9 place-items-center pointer-coarse:size-11 rounded-full text-ink2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
          >
            <ChevronRight className={cn("size-4 transition-transform motion-reduce:transition-none", open && "rotate-90")} aria-hidden="true" />
          </button>
        </TableCell>
        <TableCell>
          <div className="flex items-center gap-3">
            <span className="grid size-8 shrink-0 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
              <Icon className="size-4" />
            </span>
            <div className="min-w-0">
              <p className="truncate text-subhead">{auditTitle(entry)}</p>
              {summary ? <p className="truncate text-footnote text-ink2">{summary}</p> : null}
            </div>
          </div>
        </TableCell>
        <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 md:table-cell">{entry.actor?.name ?? "Unknown"}</TableCell>
        <TableCell className="whitespace-nowrap text-footnote text-ink2">
          <time dateTime={new Date(entry.createdAt).toISOString()} title={exact.format(entry.createdAt)}>
            {relativeTime(entry.createdAt, now)}
          </time>
        </TableCell>
      </TableRow>
      {open ? (
        <TableRow id={detailsId} className="hover:bg-transparent">
          <TableCell />
          <TableCell colSpan={3} className="pt-1 pb-4">
            <p className="mb-3 text-footnote text-ink2">
              {entry.actor?.name ?? "Unknown"} · {exact.format(entry.createdAt)}
            </p>
            <AuditDetails entry={entry} />
          </TableCell>
        </TableRow>
      ) : null}
    </>
  );
}
