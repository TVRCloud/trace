import { HeaderAction } from "@/components/layout/header-action";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { CAPTURE_REASONS, type CaptureReason, REASON_TEXT } from "@trace/shared/captures";
import { Download, MessageSquareOff, SearchX } from "lucide-react";
import { useId, useState } from "react";
import { toast } from "sonner";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { NativeSelect } from "@/components/ui/native-select";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { Spinner } from "@/components/ui/spinner";
import { Table, TableBody, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { describeError } from "@/lib/api-error";
import { cn } from "@/lib/utils";
import { captureFormatsQuery, downloadCaptureFormatsCsv } from "../api/admin-api";
import { useDebounced } from "../hooks/use-debounced";
import { SEARCH_DELAY_MS, normalizeTerm } from "../utils/search-term";
import { unmatchedTotals } from "../utils/stats";
import { AdminActions } from "./admin-actions";
import { Card } from "@/components/layout/card";
import { AdminSearchInput } from "./admin-search-input";
import { AdminTableScroll } from "./admin-table-scroll";
import { ListCardHeader } from "./list-card-header";
import { UnmatchedRow } from "./unmatched-row";
import { UnmatchedTrend } from "./unmatched-trend";

/**
 * Unmatched messages (ADR 0030): the masked outlines of bank messages the parsers could not use, most seen first.
 * Never the message text: only the shape, so a new parser rule can be written from it. Needs audit.read. The CSV
 * download (top right) follows the filters on screen.
 */
export function UnmatchedMessages() {
  const [reason, setReason] = useState<CaptureReason | "">("");
  const [search, setSearch] = useState("");
  const sender = useDebounced(normalizeTerm(search), SEARCH_DELAY_MS);
  const [saving, setSaving] = useState(false);
  const reasonId = useId();
  const searchId = useId();
  const filters = { reason, sender };
  const { data, isPending, isError, error, refetch, isRefetching, isPlaceholderData } = useQuery({ ...captureFormatsQuery(filters), placeholderData: keepPreviousData });
  const totals = data ? unmatchedTotals(data.formats) : null;
  const n = (v: number) => v.toLocaleString("en-IN");
  const caption = isPending ? (
    <SkeletonText>00 shapes, 000 messages in all</SkeletonText>
  ) : totals && totals.shapes > 0 ? (
    `${n(totals.shapes)} ${totals.shapes === 1 ? "shape" : "shapes"}, ${n(totals.messages)} ${totals.messages === 1 ? "message" : "messages"} in all`
  ) : data ? (
    reason || sender ? "No shapes match" : "0 shapes"
  ) : (
    ""
  );

  const download = async () => {
    setSaving(true);
    try {
      await downloadCaptureFormatsCsv(filters);
    } catch (e) {
      toast.error(describeError(e, "download the file"));
    } finally {
      setSaving(false);
    }
  };
  const clear = () => {
    setReason("");
    setSearch("");
  };

  return (
    <div className="grid gap-4.5">
      <UnmatchedTrend />
      <AdminActions>
        <HeaderAction variant="secondary" icon={saving ? <Spinner className="size-4" aria-label="Preparing" /> : <Download aria-hidden="true" />} label={saving ? "Preparing" : "Download CSV"} onClick={() => void download()} disabled={saving} />
      </AdminActions>
      <Card padding="none" aria-label="Unmatched messages" aria-busy={isPlaceholderData}>
        <ListCardHeader caption={caption}>
          <label htmlFor={reasonId} className="sr-only">
            Reason
          </label>
          <NativeSelect id={reasonId} variant="pill" value={reason} onChange={(e) => setReason(e.target.value as CaptureReason | "")}>
            <option value="">Any reason</option>
            {CAPTURE_REASONS.map((r) => (
              <option key={r} value={r}>
                {REASON_TEXT[r]}
              </option>
            ))}
          </NativeSelect>
          <AdminSearchInput id={searchId} label="Search by sender" value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search by sender" className="w-full sm:w-64" />
        </ListCardHeader>
        {isPending ? (
          <SkeletonRows count={5} label="Loading unmatched messages" className="p-1" />
        ) : isError || !data ? (
          <CardError error={error} what="load unmatched messages" onRetry={() => void refetch()} retrying={isRefetching} className="m-4" />
        ) : data.formats.length === 0 ? (
          reason || sender ? (
            <div className="grid justify-items-center gap-2 px-6 py-12 text-center">
              <SearchX className="size-6 text-ink3" aria-hidden="true" />
              <p className="text-subhead">Nothing matches these filters</p>
              <Button variant="secondary" size="sm" onClick={clear}>
                Clear filters
              </Button>
            </div>
          ) : (
            <EmptyState icon={MessageSquareOff} title="Nothing unmatched yet" body="When a bank message can't be read, its masked outline appears here so a parser rule can be written for it." />
          )
        ) : (
          <>
            <AdminTableScroll label="Unmatched messages table" className={cn("transition-opacity", isPlaceholderData && "opacity-60")}>
              <Table className="table-fixed">
                <colgroup>
                  <col />
                  <col className="hidden w-48 md:table-column" />
                  <col className="w-24" />
                  <col className="hidden w-40 lg:table-column" />
                </colgroup>
                <TableHeader>
                  <TableRow className="hover:bg-transparent">
                    <TableHead>Outline</TableHead>
                    <TableHead className="hidden md:table-cell">Sender</TableHead>
                    <TableHead className="text-right">Seen</TableHead>
                    <TableHead className="hidden lg:table-cell">Dates</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {data.formats.map((f) => (
                    <UnmatchedRow key={f.id} item={f} />
                  ))}
                </TableBody>
              </Table>
            </AdminTableScroll>
          </>
        )}
      </Card>
    </div>
  );
}
