import { useMemo } from "react";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";

/**
 * The waiting saves of one kind of row ("transaction", "account", …): `creates`
 * to show as "Sending…" rows in the list, and `pendingIds` of rows with an
 * edit on its way.
 */
export function usePendingWrites(entity: string): { creates: OutboxEntry[]; pendingIds: Set<string>; failedIds: Set<string> } {
  const entries = useOutbox();
  return useMemo(() => {
    const mine = entries.filter((e) => e.kind.startsWith(`${entity}.`));
    return {
      creates: mine.filter((e) => e.kind.endsWith(".create")),
      pendingIds: new Set(mine.filter((e) => e.status !== "failed" && e.entityId).map((e) => e.entityId as string)),
      failedIds: new Set(mine.filter((e) => e.status === "failed" && e.entityId).map((e) => e.entityId as string)),
    };
  }, [entries, entity]);
}
