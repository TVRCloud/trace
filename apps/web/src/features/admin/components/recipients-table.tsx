import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { cn } from "@/lib/utils";
import { announcementDetailQuery } from "../api/admin-dashboard-api";
import { phoneStatus } from "../utils/delivery";
import { popCursor, pushCursor } from "../utils/table";
import { StatusPill } from "./status-pill";
import { TablePager } from "./table-pager";

type Step = { cursor: string | undefined; start: number };
const readAt = new Intl.DateTimeFormat("en-IN", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit", hour12: false });

/** Who got a message and how: phone status (with the reason when waiting) and when they read it. Paged by the server's cursor. */
export function RecipientsTable({ id, total }: { id: string; total: number }) {
  const [steps, setSteps] = useState<readonly Step[]>([{ cursor: undefined, start: 0 }]);
  const step = steps.at(-1)!;
  const { data, isPending, isError, error, refetch, isRefetching, isPlaceholderData } = useQuery({ ...announcementDetailQuery(id, step.cursor), placeholderData: keepPreviousData });
  const now = Date.now();
  if (isPending) return <SkeletonRows count={4} label="Loading people" />;
  if (isError || !data) return <CardError error={error} what="load who got this message" onRetry={() => void refetch()} retrying={isRefetching} className="m-4" />;
  const people = data.people;
  return (
    <div className={cn("transition-opacity", isPlaceholderData && "opacity-60")} aria-busy={isPlaceholderData}>
      {people.length === 0 ? (
        <p className="px-4 py-8 text-center text-body-sm text-ink2">No one got this message.</p>
      ) : (
        <Table>
          <TableHeader>
            <TableRow className="hover:bg-transparent">
              <TableHead>Person</TableHead>
              <TableHead>Phone</TableHead>
              <TableHead className="hidden sm:table-cell">Read</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {people.map((p) => (
              <TableRow key={p.userId}>
                <TableCell className="max-w-[min(18rem,40vw)]">
                  <p className="truncate text-subhead">{p.name}</p>
                  <p className="truncate text-footnote text-ink2">{p.email}</p>
                </TableCell>
                <TableCell>
                  <StatusPill {...phoneStatus(p, now)} />
                </TableCell>
                <TableCell className="hidden whitespace-nowrap text-footnote text-ink2 sm:table-cell">{p.readAt ? <time dateTime={new Date(p.readAt).toISOString()}>{readAt.format(p.readAt)}</time> : "Not yet"}</TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      )}
      <TablePager
        range={people.length ? `${(step.start + 1).toLocaleString("en-IN")} to ${(step.start + people.length).toLocaleString("en-IN")} of ${total.toLocaleString("en-IN")}` : ""}
        hasPrevious={steps.length > 1}
        hasNext={!!data.nextCursor}
        onPrevious={() => setSteps(popCursor)}
        onNext={() => data.nextCursor && setSteps((s) => pushCursor(s, { cursor: data.nextCursor!, start: step.start + people.length }))}
        busy={isPlaceholderData}
      />
    </div>
  );
}
