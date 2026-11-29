import type { CaptureItem, SyncResult } from "@trace/shared/captures";
import { capture } from "trace-capture";
import { api } from "@/lib/api-client";
import { toCaptureItem } from "@/utils/capture-item";

// Sends what the phone caught (ADR 0025): read the outbox, parse each message
// on the phone, send only parsed fields and the content hash, then mark the
// rows. Runs from the background task and when the app opens. The message
// text never leaves this function.

const BATCH = 50;
let running: Promise<SyncSummary> | null = null;

export type SyncSummary = { sent: number; created: number; queued: number; dropped: number; failed: boolean };

async function run(): Promise<SyncSummary> {
  const summary: SyncSummary = { sent: 0, created: 0, queued: 0, dropped: 0, failed: false };
  if (!capture) return summary;
  // A few batches per run at most; the next run carries on.
  for (let round = 0; round < 5; round++) {
    const ready = capture.readyItems(BATCH);
    if (!ready.length) break;
    const items: CaptureItem[] = [];
    const dropped: string[] = [];
    for (const o of ready) {
      const item = toCaptureItem(o);
      if (item) items.push(item);
      else dropped.push(o.id);
    }
    capture.markItems(dropped, "dropped");
    summary.dropped += dropped.length;
    if (!items.length) continue;
    const res = await api.api.captures.sync.$post({ json: { items } }).catch(() => null);
    // Offline, signed out or a server error: keep them for the next run.
    if (!res?.ok) {
      summary.failed = true;
      break;
    }
    const { results } = (await res.json()) as { results: SyncResult[] };
    capture.markItems(results.filter((r) => r.outcome !== "rejected").map((r) => r.id), "sent");
    capture.markItems(results.filter((r) => r.outcome === "rejected").map((r) => r.id), "dropped");
    summary.sent += results.length;
    summary.created += results.filter((r) => r.outcome === "created").length;
    summary.queued += results.filter((r) => r.outcome === "queued").length;
  }
  return summary;
}

/** Parses and sends waiting messages; calls made while one runs share it. */
export function syncCaptures(): Promise<SyncSummary> {
  running ??= run().finally(() => {
    running = null;
  });
  return running;
}
