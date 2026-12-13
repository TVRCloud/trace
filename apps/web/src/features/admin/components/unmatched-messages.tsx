import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { CAPTURE_REASONS, type CaptureReason, REASON_TEXT } from "@trace/shared/captures";
import { Download, MessageSquareOff, Search } from "lucide-react";
import { useId, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { describeError } from "@/lib/api-error";
import { cn } from "@/lib/utils";
import { toast } from "sonner";
import { type CaptureFormat, captureFormatsQuery, downloadCaptureFormatsCsv } from "../api/admin-api";
import { useDebounced } from "../hooks/use-debounced";
import { outlineParts } from "../utils/outline-parts";

const day = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium" });

function reasonLabel(reason: string): string {
  return REASON_TEXT[reason as CaptureReason] ?? reason;
}

function Outline({ format }: { format: string }) {
  return (
    <p className="break-words text-body-sm">
      {outlineParts(format).map((part, i) =>
        part.token ? (
          <span key={i} className="text-ink3">
            {part.text}
          </span>
        ) : (
          <span key={i}>{part.text}</span>
        ),
      )}
    </p>
  );
}

function Row({ item }: { item: CaptureFormat }) {
  return (
    <li className="grid gap-1 py-3 sm:grid-cols-[minmax(0,1fr)_auto] sm:gap-x-6">
      <div className="min-w-0">
        <p className="text-footnote font-semibold text-ink2">{reasonLabel(item.reason)}</p>
        <Outline format={item.format} />
        <p className="text-caption2 text-ink3">
          {item.sender} · parser v{item.parserVersion} · first {day.format(item.firstSeenAt)} · last {day.format(item.lastSeenAt)}
        </p>
      </div>
      <p className="tabular text-subhead sm:text-right" aria-label={`Seen ${item.count} times`}>
        {item.count}
        <span className="ml-1 text-caption2 font-normal text-ink3">seen</span>
      </p>
    </li>
  );
}

/**
 * Unmatched messages (ADR 0030): the masked outlines of bank messages the parsers could not use, most seen first.
 * Never the message text: only the shape, so a new parser rule can be written from it. Needs audit.read.
 */
export function UnmatchedMessages() {
  const [reason, setReason] = useState<CaptureReason | "">("");
  const [search, setSearch] = useState("");
  const sender = useDebounced(search.trim());
  const [saving, setSaving] = useState(false);
  const reasonId = useId();
  const searchId = useId();
  const filters = { reason, sender };
  const { data, isPending, isError, error, refetch, isRefetching, isPlaceholderData } = useQuery({ ...captureFormatsQuery(filters), placeholderData: keepPreviousData });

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

  return (
    <section className="grid gap-3" aria-label="Unmatched messages">
      <div className="flex flex-wrap items-center gap-2">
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
        <div className="relative min-w-40 flex-1">
          <label htmlFor={searchId} className="sr-only">
            Search by sender
          </label>
          <Search className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-ink3" aria-hidden="true" />
          <Input id={searchId} type="search" value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search by sender" className="h-10 rounded-full pl-9" />
        </div>
        <Button variant="secondary" onClick={() => void download()} disabled={saving}>
          <Download className="size-4" aria-hidden="true" />
          {saving ? "Preparing" : "Download CSV"}
        </Button>
      </div>
      <div className="rounded-xl bg-card px-5 py-1 ring-1 ring-line2">
        {isPending ? (
          <SkeletonRows count={5} label="Loading unmatched messages" className="-mx-3" />
        ) : isError || !data ? (
          <CardError error={error} what="load unmatched messages" onRetry={() => void refetch()} retrying={isRefetching} className="my-3" />
        ) : data.formats.length === 0 ? (
          reason || sender ? (
            <p className="py-8 text-center text-body-sm text-ink2">Nothing matches these filters.</p>
          ) : (
            <EmptyState icon={MessageSquareOff} title="Nothing unmatched yet" body="Outlines of bank messages the parsers couldn't use appear here." />
          )
        ) : (
          <ul aria-busy={isPlaceholderData} className={cn("divide-y divide-line2 transition-opacity", isPlaceholderData && "opacity-60")}>
            {data.formats.map((f) => (
              <Row key={f.id} item={f} />
            ))}
          </ul>
        )}
      </div>
    </section>
  );
}
