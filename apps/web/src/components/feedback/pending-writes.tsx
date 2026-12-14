import { CircleAlert, CloudUpload, X } from "lucide-react";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { removeEntry } from "@/lib/outbox";

/**
 * Saves waiting for the connection, at the top of their list (issue #56):
 * "Sending…" while they wait, "Couldn't save, tap to fix" when the API said
 * no, which reopens the form with what was typed (`onFix`).
 */
export function PendingWrites({ entries, onFix }: { entries: OutboxEntry[]; onFix: (entry: OutboxEntry) => void }) {
  if (!entries.length) return null;
  return (
    <ul aria-label="Waiting to save" className="mb-2 flex flex-col">
      {entries.map((entry) => (
        <li key={entry.key} className="flex min-h-15 items-center gap-3 rounded-lg px-3 py-2">
          <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
            {entry.status === "failed" ? <CircleAlert className="size-4.5" /> : <CloudUpload className="size-4.5" />}
          </span>
          {entry.status === "failed" ? (
            <button type="button" onClick={() => onFix(entry)} className="min-w-0 flex-1 rounded-md text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
              <span className="block truncate text-body font-medium">{entry.label}</span>
              {/* One that failed with a row it needs says which, so they're fixed together. */}
              <span className="block truncate text-footnote text-expense">{entry.blockedBy && entry.error ? entry.error : "Couldn't save, tap to fix"}</span>
            </button>
          ) : (
            <span className="min-w-0 flex-1">
              <span className="block truncate text-body font-medium">{entry.label}</span>
              <span className="block truncate text-footnote text-ink2">Sending…</span>
            </span>
          )}
          {entry.status === "failed" ? (
            <button
              type="button"
              onClick={() => removeEntry(entry.key)}
              aria-label={`Discard ${entry.label}`}
              className="grid size-9 shrink-0 pointer-coarse:size-11 place-items-center rounded-full text-ink2 transition-colors hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 focus-visible:outline-none"
            >
              <X className="size-4" aria-hidden="true" />
            </button>
          ) : null}
        </li>
      ))}
    </ul>
  );
}
